import Foundation
import Darwin
import AirNetCore

final class HelperDaemon {
    private var managedProcess: Process?
    private var currentConfigPath: String?
    private let lock = NSLock()
    private var serverFD: Int32 = -1
    private var shouldStop = false

    func run() {
        signal(SIGPIPE, SIG_IGN)

        let socketPath = HelperConstants.socketPath
        unlink(socketPath)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            log("Failed to create Unix socket: \(String(cString: strerror(errno)))")
            exit(1)
        }
        serverFD = fd

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8CString)
        withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
            pathBytes.withUnsafeBytes { src in
                rawBuf.copyMemory(from: src)
            }
        }

        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindRes == 0 else {
            log("Failed to bind \(socketPath): \(String(cString: strerror(errno)))")
            close(fd)
            exit(1)
        }

        chmod(socketPath, 0o666)

        guard listen(fd, 16) == 0 else {
            log("Failed to listen on \(socketPath): \(String(cString: strerror(errno)))")
            close(fd)
            exit(1)
        }

        log("AirNetHelper v\(HelperConstants.helperVersion) listening on \(socketPath)")

        while !shouldStop {
            var clientAddr = sockaddr_un()
            var clientLen = socklen_t(MemoryLayout<sockaddr_un>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    Darwin.accept(fd, sockPtr, &clientLen)
                }
            }
            if clientFD < 0 {
                if errno == EINTR { continue }
                if shouldStop { break }
                continue
            }
            handleClient(fd: clientFD)
            close(clientFD)
        }

        shutdown()
    }

    func shutdown() {
        shouldStop = true
        stopManagedCore()
        if serverFD >= 0 {
            close(serverFD)
            serverFD = -1
        }
        unlink(HelperConstants.socketPath)
    }

    private func handleClient(fd: Int32) {
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var data = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &buf, buf.count)
            if n <= 0 { break }
            data.append(buf, count: n)
            if buf[0..<n].contains(0x0A) { break }
            if data.count > 65536 { break }
        }

        let response: HelperResponse
        do {
            let request = try JSONDecoder().decode(HelperRequest.self, from: data)
            response = dispatch(request)
        } catch {
            response = HelperResponse(ok: false, message: "Invalid JSON request: \(error.localizedDescription)")
        }

        if var out = try? JSONEncoder().encode(response) {
            out.append(0x0A)
            out.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return }
                var sent = 0
                while sent < raw.count {
                    let n = Darwin.write(fd, base.advanced(by: sent), raw.count - sent)
                    if n <= 0 { break }
                    sent += n
                }
            }
        }
    }

    private func dispatch(_ req: HelperRequest) -> HelperResponse {
        switch req.action {
        case .ping:
            return HelperResponse(
                ok: true,
                message: "pong",
                version: HelperConstants.helperVersion
            )

        case .status:
            lock.lock()
            let running = managedProcess?.isRunning == true
            let pid = running ? managedProcess?.processIdentifier : nil
            let cfg = currentConfigPath
            lock.unlock()
            return HelperResponse(
                ok: true,
                version: HelperConstants.helperVersion,
                coreRunning: running,
                corePID: pid,
                configPath: cfg
            )

        case .startCore:
            guard let binaryPath = req.binaryPath,
                  let configPath = req.configPath,
                  let workDir = req.workDir else {
                return HelperResponse(ok: false, message: "Missing binaryPath, configPath, or workDir")
            }
            return startManagedCore(
                binaryPath: binaryPath,
                configPath: configPath,
                workDir: workDir,
                logPath: req.logPath
            )

        case .stopCore:
            stopManagedCore()
            return HelperResponse(ok: true, message: "Core stopped", coreRunning: false)

        case .setDNS:
            guard let service = req.serviceName, !service.isEmpty,
                  let servers = req.dnsServers, !servers.isEmpty else {
                return HelperResponse(ok: false, message: "Missing serviceName or dnsServers")
            }
            return runSetDNS(service: service, servers: servers)

        case .restoreDNS:
            guard let service = req.serviceName, !service.isEmpty else {
                return HelperResponse(ok: false, message: "Missing serviceName")
            }
            let servers = req.dnsServers ?? []
            return runSetDNS(service: service, servers: servers.isEmpty ? ["Empty"] : servers)
        }
    }

    private func startManagedCore(
        binaryPath: String,
        configPath: String,
        workDir: String,
        logPath: String?
    ) -> HelperResponse {
        let fm = FileManager.default
        let resolvedBin = URL(fileURLWithPath: binaryPath).standardizedFileURL.path
        let resolvedCfg = URL(fileURLWithPath: configPath).standardizedFileURL.path
        let resolvedWork = URL(fileURLWithPath: workDir).standardizedFileURL.path

        // Strict binary allow-list: executable filename must identify mihomo
        let binName = URL(fileURLWithPath: resolvedBin).lastPathComponent.lowercased()
        guard binName.contains("mihomo"), fm.isExecutableFile(atPath: resolvedBin) else {
            return HelperResponse(ok: false, message: "Rejected unauthorized binary path: \(resolvedBin)")
        }

        // Strict config validation
        guard (resolvedCfg.hasSuffix(".yaml") || resolvedCfg.hasSuffix(".yml")),
              fm.fileExists(atPath: resolvedCfg) else {
            return HelperResponse(ok: false, message: "Invalid config path: \(resolvedCfg)")
        }

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: resolvedWork, isDirectory: &isDir), isDir.boolValue else {
            return HelperResponse(ok: false, message: "Invalid workDir: \(resolvedWork)")
        }

        stopManagedCore()

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: resolvedBin)
        proc.arguments = ["-d", resolvedWork, "-f", resolvedCfg]

        if let logPath {
            if !fm.fileExists(atPath: logPath) {
                fm.createFile(atPath: logPath, contents: nil)
            }
            if let handle = FileHandle(forWritingAtPath: logPath) {
                handle.seekToEndOfFile()
                proc.standardOutput = handle
                proc.standardError = handle
            }
        }

        do {
            try proc.run()
            lock.lock()
            managedProcess = proc
            currentConfigPath = resolvedCfg
            lock.unlock()
            log("Started mihomo (pid \(proc.processIdentifier)) with config \(resolvedCfg)")
            return HelperResponse(
                ok: true,
                message: "Core started",
                version: HelperConstants.helperVersion,
                coreRunning: true,
                corePID: proc.processIdentifier,
                configPath: resolvedCfg
            )
        } catch {
            log("Failed to launch mihomo: \(error.localizedDescription)")
            return HelperResponse(ok: false, message: error.localizedDescription)
        }
    }

    private func stopManagedCore() {
        lock.lock()
        let proc = managedProcess
        managedProcess = nil
        currentConfigPath = nil
        lock.unlock()

        guard let proc else { return }
        if proc.isRunning {
            let pid = proc.processIdentifier
            log("Stopping mihomo (pid \(pid))")
            proc.terminate()
            let deadline = Date().addingTimeInterval(2.5)
            while proc.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if proc.isRunning {
                kill(pid, SIGKILL)
            }
        }
    }

    private func runSetDNS(service: String, servers: [String]) -> HelperResponse {
        // Validate every server is either "Empty" or a valid IP literal
        for srv in servers {
            if srv == "Empty" { continue }
            var ipv4 = in_addr()
            var ipv6 = in6_addr()
            let isV4 = srv.withCString { inet_pton(AF_INET, $0, &ipv4) } == 1
            let isV6 = srv.withCString { inet_pton(AF_INET6, $0, &ipv6) } == 1
            guard isV4 || isV6 else {
                return HelperResponse(ok: false, message: "Invalid DNS server value: \(srv)")
            }
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/networksetup")
        proc.arguments = ["-setdnsservers", service] + servers
        do {
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                return HelperResponse(ok: true, message: "DNS updated for \(service)")
            } else {
                return HelperResponse(ok: false, message: "networksetup exited with \(proc.terminationStatus)")
            }
        } catch {
            return HelperResponse(ok: false, message: error.localizedDescription)
        }
    }

    private func log(_ message: String) {
        let ts = ISO8601DateFormatter().string(from: Date())
        print("[\(ts)] [AirNetHelper] \(message)")
        fflush(stdout)
    }
}

let daemon = HelperDaemon()

let sigTermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .global())
signal(SIGTERM, SIG_IGN)
sigTermSource.setEventHandler {
    daemon.shutdown()
    exit(0)
}
sigTermSource.resume()

let sigIntSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .global())
signal(SIGINT, SIG_IGN)
sigIntSource.setEventHandler {
    daemon.shutdown()
    exit(0)
}
sigIntSource.resume()

daemon.run()
