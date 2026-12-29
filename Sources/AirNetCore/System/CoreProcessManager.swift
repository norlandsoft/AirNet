import Foundation

public enum CoreManagerError: LocalizedError {
    case mihomoNotFound
    case helperNotInstalled
    case helperSourceBinaryNotFound
    case startFailed(String)
    case adminAuthFailed(String)

    public var errorDescription: String? {
        switch self {
        case .mihomoNotFound:
            return "未找到 mihomo 内核程序，请运行 scripts/fetch-core.sh 或安装 mihomo"
        case .helperNotInstalled:
            return "开启 TUN 模式需要先安装 AirNet 特权服务（仅需授权一次）"
        case .helperSourceBinaryNotFound:
            return "未找到 AirNetHelper 编译产物，请先编译项目"
        case .startFailed(let detail):
            return "启动 mihomo 内核失败：\(detail)"
        case .adminAuthFailed(let detail):
            return "管理员授权未完成或安装失败：\(detail)"
        }
    }
}

public final class CoreProcessManager {
    private var localProcess: Process?
    private let helperClient: HelperIPCClient
    public private(set) var runningViaHelper: Bool = false

    public init(helperClient: HelperIPCClient = HelperIPCClient()) {
        self.helperClient = helperClient
    }

    public var isHelperReachable: Bool {
        helperClient.isHelperReachable()
    }

    public func helperStatus() -> HelperResponse? {
        try? helperClient.status()
    }

    /// Starts mihomo either directly (user mode) or through AirNetHelper (privileged TUN mode).
    public func start(configPath: String, workDir: String, tunEnabled: Bool) throws {
        guard let mihomoPath = StoragePaths.resolveMihomoBinaryPath() else {
            throw CoreManagerError.mihomoNotFound
        }

        stop()
        StoragePaths.syncGeoAssetsIfNeeded()

        let logPath = StoragePaths.mihomoLogFile.path

        if tunEnabled {
            guard helperClient.isHelperReachable() else {
                throw CoreManagerError.helperNotInstalled
            }
            let resp = try helperClient.startCore(
                binaryPath: mihomoPath,
                configPath: configPath,
                workDir: workDir,
                logPath: logPath
            )
            guard resp.ok else {
                throw CoreManagerError.startFailed(resp.message ?? "特权服务返回错误")
            }
            runningViaHelper = true
            return
        }

        // Non-TUN user mode: launch mihomo directly
        let process = Process()
        process.executableURL = URL(fileURLWithPath: mihomoPath)
        process.arguments = ["-d", workDir, "-f", configPath]

        FileManager.default.createFile(atPath: logPath, contents: nil)
        if let logHandle = FileHandle(forWritingAtPath: logPath) {
            logHandle.seekToEndOfFile()
            process.standardOutput = logHandle
            process.standardError = logHandle
        }

        do {
            try process.run()
            self.localProcess = process
            self.runningViaHelper = false
        } catch {
            throw CoreManagerError.startFailed(error.localizedDescription)
        }
    }

    public func stop() {
        if let proc = localProcess {
            if proc.isRunning {
                proc.terminate()
                let deadline = Date().addingTimeInterval(2.0)
                while proc.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if proc.isRunning {
                    kill(proc.processIdentifier, SIGKILL)
                }
            }
            localProcess = nil
        }

        if runningViaHelper || helperClient.isHelperReachable() {
            _ = try? helperClient.stopCore()
            runningViaHelper = false
        }
    }

    public var isLocalProcessRunning: Bool {
        localProcess?.isRunning == true
    }

    /// Installs AirNetHelper as a macOS LaunchDaemon via native admin password prompt.
    public func installPrivilegedHelper() throws {
        guard let sourceBin = StoragePaths.resolveHelperSourceBinaryPath() else {
            throw CoreManagerError.helperSourceBinaryNotFound
        }

        let plistContent = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>\(HelperConstants.launchDaemonLabel)</string>
            <key>ProgramArguments</key>
            <array>
                <string>\(HelperConstants.installedBinaryPath)</string>
            </array>
            <key>RunAtLoad</key>
            <true/>
            <key>KeepAlive</key>
            <true/>
            <key>StandardOutPath</key>
            <string>/var/log/airnet-helper.log</string>
            <key>StandardErrorPath</key>
            <string>/var/log/airnet-helper.log</string>
        </dict>
        </plist>
        """

        let tempPlist = FileManager.default.temporaryDirectory.appendingPathComponent("com.airnet.helper.plist")
        try plistContent.write(to: tempPlist, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: tempPlist) }

        let shellCmd = """
        mkdir -p /Library/PrivilegedHelperTools && \
        launchctl bootout system/\(HelperConstants.launchDaemonLabel) 2>/dev/null || true; \
        cp '\(sourceBin)' '\(HelperConstants.installedBinaryPath)' && \
        chown root:wheel '\(HelperConstants.installedBinaryPath)' && \
        chmod 755 '\(HelperConstants.installedBinaryPath)' && \
        cp '\(tempPlist.path)' '\(HelperConstants.launchDaemonPlistPath)' && \
        chown root:wheel '\(HelperConstants.launchDaemonPlistPath)' && \
        chmod 644 '\(HelperConstants.launchDaemonPlistPath)' && \
        launchctl bootstrap system '\(HelperConstants.launchDaemonPlistPath)' && \
        launchctl kickstart -k system/\(HelperConstants.launchDaemonLabel)
        """

        try runWithAdminPrivileges(shellCommand: shellCmd)
    }

    /// Uninstalls AirNetHelper LaunchDaemon via native admin password prompt.
    public func uninstallPrivilegedHelper() throws {
        _ = try? helperClient.stopCore()
        let shellCmd = """
        launchctl bootout system/\(HelperConstants.launchDaemonLabel) 2>/dev/null || true; \
        rm -f '\(HelperConstants.launchDaemonPlistPath)' '\(HelperConstants.installedBinaryPath)' '\(HelperConstants.socketPath)'
        """
        try runWithAdminPrivileges(shellCommand: shellCmd)
    }

    private func runWithAdminPrivileges(shellCommand: String) throws {
        let escaped = shellCommand
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let scriptSource = "do shell script \"\(escaped)\" with administrator privileges"

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", scriptSource]
        let errPipe = Pipe()
        proc.standardError = errPipe

        try proc.run()
        proc.waitUntilExit()

        if proc.terminationStatus != 0 {
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let errMsg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "未知错误"
            throw CoreManagerError.adminAuthFailed(errMsg)
        }
    }
}
