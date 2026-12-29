import Foundation

public struct DNSBackupRecord: Codable, Sendable {
    public let serviceName: String
    public let servers: [String] // empty array means DHCP ("Empty")
}

public final class SystemProxyManager: Sendable {
    public static let shared = SystemProxyManager()

    private init() {}

    /// Lists enabled primary network services on macOS (e.g., Wi-Fi, Ethernet, USB LAN).
    public func listActiveNetworkServices() -> [String] {
        guard let output = runNetworkSetup(["-listallnetworkservices"]) else {
            return ["Wi-Fi"]
        }
        let lines = output
            .components(separatedBy: .newlines)
            .dropFirst() // header line: "An asterisk (*) denotes..."
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("*") }

        let ignoredKeywords = ["Bluetooth", "iPhone USB", "Thunderbolt Bridge", "VPN", "Tailscale", "utun"]
        let filtered = lines.filter { service in
            !ignoredKeywords.contains { kw in service.localizedCaseInsensitiveContains(kw) }
        }
        return filtered.isEmpty ? lines : filtered
    }

    public func enableSystemProxy(host: String = "127.0.0.1", port: Int, bypassDomains: [String]) throws {
        let services = listActiveNetworkServices()
        let portStr = String(port)

        for service in services {
            _ = runNetworkSetup(["-setwebproxy", service, host, portStr])
            _ = runNetworkSetup(["-setsecurewebproxy", service, host, portStr])
            _ = runNetworkSetup(["-setsocksfirewallproxy", service, host, portStr])
            _ = runNetworkSetup(["-setwebproxystate", service, "on"])
            _ = runNetworkSetup(["-setsecurewebproxystate", service, "on"])
            _ = runNetworkSetup(["-setsocksfirewallproxystate", service, "on"])

            if !bypassDomains.isEmpty {
                var args = ["-setproxybypassdomains", service]
                args.append(contentsOf: bypassDomains)
                _ = runNetworkSetup(args)
            }
        }
    }

    public func disableSystemProxy() {
        let services = listActiveNetworkServices()
        for service in services {
            _ = runNetworkSetup(["-setwebproxystate", service, "off"])
            _ = runNetworkSetup(["-setsecurewebproxystate", service, "off"])
            _ = runNetworkSetup(["-setsocksfirewallproxystate", service, "off"])
        }
    }

    /// Backs up current macOS DNS servers and sets public DNS IPs so TUN auto-route reliably hijacks DNS.
    public func applyTunDNSIfNeeded(helperClient: HelperIPCClient?) {
        let backupURL = StoragePaths.dnsBackupFile
        let services = listActiveNetworkServices()

        // Only backup if we haven't already backed up an active takeover
        if !FileManager.default.fileExists(atPath: backupURL.path) {
            var records: [DNSBackupRecord] = []
            for service in services {
                let current = getDNSServers(for: service)
                records.append(DNSBackupRecord(serviceName: service, servers: current))
            }
            if let data = try? JSONEncoder().encode(records) {
                try? data.write(to: backupURL, options: .atomic)
            }
        }

        let targetDNS = ["223.5.5.5", "1.1.1.1"]
        for service in services {
            if let client = helperClient,
               (try? client.send(HelperRequest(action: .setDNS, serviceName: service, dnsServers: targetDNS)).ok) == true {
                continue
            }
            var args = ["-setdnsservers", service]
            args.append(contentsOf: targetDNS)
            _ = runNetworkSetup(args)
        }
    }

    /// Restores macOS DNS servers from backup (or clears to DHCP) when TUN mode stops.
    public func restoreTunDNSIfNeeded(helperClient: HelperIPCClient?) {
        let backupURL = StoragePaths.dnsBackupFile
        guard let data = try? Data(contentsOf: backupURL),
              let records = try? JSONDecoder().decode([DNSBackupRecord].self, from: data) else {
            return
        }

        for record in records {
            if let client = helperClient,
               (try? client.send(HelperRequest(action: .restoreDNS, serviceName: record.serviceName, dnsServers: record.servers)).ok) == true {
                continue
            }
            if record.servers.isEmpty {
                _ = runNetworkSetup(["-setdnsservers", record.serviceName, "Empty"])
            } else {
                var args = ["-setdnsservers", record.serviceName]
                args.append(contentsOf: record.servers)
                _ = runNetworkSetup(args)
            }
        }

        try? FileManager.default.removeItem(at: backupURL)
    }

    private func getDNSServers(for service: String) -> [String] {
        guard let output = runNetworkSetup(["-getdnsservers", service]) else {
            return []
        }
        if output.contains("There aren't any DNS Servers") {
            return []
        }
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    @discardableResult
    private func runNetworkSetup(_ arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
