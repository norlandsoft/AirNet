import Foundation

public enum StoragePaths {
    public static var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("AirNet", isDirectory: true)
    }

    public static var profilesDir: URL {
        appSupportDir.appendingPathComponent("profiles", isDirectory: true)
    }

    public static var runtimeDir: URL {
        appSupportDir.appendingPathComponent("runtime", isDirectory: true)
    }

    public static var logsDir: URL {
        appSupportDir.appendingPathComponent("logs", isDirectory: true)
    }

    public static var runtimeConfigFile: URL {
        runtimeDir.appendingPathComponent("config.yaml")
    }

    public static var mihomoLogFile: URL {
        logsDir.appendingPathComponent("mihomo.log")
    }

    public static var settingsFile: URL {
        appSupportDir.appendingPathComponent("settings.json")
    }

    public static var rulesFile: URL {
        appSupportDir.appendingPathComponent("rules.json")
    }

    public static var profilesIndexFile: URL {
        appSupportDir.appendingPathComponent("profiles.json")
    }

    public static var dnsBackupFile: URL {
        runtimeDir.appendingPathComponent("dns_backup.json")
    }

    public static func ensureDirectories() throws {
        let fm = FileManager.default
        for dir in [appSupportDir, profilesDir, runtimeDir, logsDir] {
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        }
    }

    public static func profileFileURL(fileName: String) -> URL {
        profilesDir.appendingPathComponent(fileName)
    }

    /// Resolves the mihomo binary location across bundled .app, project dev folder, Homebrew, and local fallback.
    public static func resolveMihomoBinaryPath() -> String? {
        let fm = FileManager.default
        var candidates: [String] = []

        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent("core/mihomo").path)
        }
        candidates.append("/opt/AirNet/Resources/core/mihomo")
        candidates.append(appSupportDir.appendingPathComponent("core/mihomo").path)
        candidates.append("/opt/homebrew/bin/mihomo")
        candidates.append("/usr/local/bin/mihomo")
        candidates.append("/Applications/Clash Verge.app/Contents/MacOS/verge-mihomo")

        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    /// Resolves the bundled or compiled AirNetHelper executable path for privileged installation.
    public static func resolveHelperSourceBinaryPath() -> String? {
        let fm = FileManager.default
        var candidates: [String] = []

        if let resourceURL = Bundle.main.resourceURL {
            candidates.append(resourceURL.appendingPathComponent("helper/AirNetHelper").path)
        }
        if let execDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            candidates.append(execDir.appendingPathComponent("AirNetHelper").path)
        }
        candidates.append("/opt/AirNet/.build/release/AirNetHelper")
        candidates.append("/opt/AirNet/.build/debug/AirNetHelper")

        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    /// Copies GeoIP/GeoSite/MMDB assets into `runtimeDir` if missing so mihomo starts reliably.
    public static func syncGeoAssetsIfNeeded() {
        let fm = FileManager.default
        let assetNames = ["Country.mmdb", "geoip.dat", "geosite.dat", "ASN.mmdb"]
        var sourceDirs: [URL] = []

        if let resourceURL = Bundle.main.resourceURL {
            sourceDirs.append(resourceURL.appendingPathComponent("core", isDirectory: true))
        }
        sourceDirs.append(URL(fileURLWithPath: "/opt/AirNet/Resources/core", isDirectory: true))
        sourceDirs.append(URL(fileURLWithPath: "/Applications/Clash Verge.app/Contents/Resources/resources", isDirectory: true))

        for name in assetNames {
            let dest = runtimeDir.appendingPathComponent(name)
            if fm.fileExists(atPath: dest.path) { continue }
            for dir in sourceDirs {
                let src = dir.appendingPathComponent(name)
                if fm.fileExists(atPath: src.path) {
                    try? fm.copyItem(at: src, to: dest)
                    break
                }
            }
        }
    }
}
