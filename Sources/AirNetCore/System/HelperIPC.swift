import Foundation
import Darwin

public enum HelperConstants {
    public static let socketPath = "/var/run/airnet-helper.sock"
    public static let installedBinaryPath = "/Library/PrivilegedHelperTools/airnet-helper"
    public static let launchDaemonPlistPath = "/Library/LaunchDaemons/com.airnet.helper.plist"
    public static let launchDaemonLabel = "com.airnet.helper"
    public static let helperVersion = "1.0.0"
}

public enum HelperAction: String, Codable, Sendable {
    case ping
    case status
    case startCore = "start_core"
    case stopCore = "stop_core"
    case setDNS = "set_dns"
    case restoreDNS = "restore_dns"
}

public struct HelperRequest: Codable, Sendable {
    public let action: HelperAction
    public let binaryPath: String?
    public let configPath: String?
    public let workDir: String?
    public let logPath: String?
    public let serviceName: String?
    public let dnsServers: [String]?

    public init(
        action: HelperAction,
        binaryPath: String? = nil,
        configPath: String? = nil,
        workDir: String? = nil,
        logPath: String? = nil,
        serviceName: String? = nil,
        dnsServers: [String]? = nil
    ) {
        self.action = action
        self.binaryPath = binaryPath
        self.configPath = configPath
        self.workDir = workDir
        self.logPath = logPath
        self.serviceName = serviceName
        self.dnsServers = dnsServers
    }
}

public struct HelperResponse: Codable, Sendable {
    public let ok: Bool
    public let message: String?
    public let version: String?
    public let coreRunning: Bool?
    public let corePID: Int32?
    public let configPath: String?

    public init(
        ok: Bool,
        message: String? = nil,
        version: String? = nil,
        coreRunning: Bool? = nil,
        corePID: Int32? = nil,
        configPath: String? = nil
    ) {
        self.ok = ok
        self.message = message
        self.version = version
        self.coreRunning = coreRunning
        self.corePID = corePID
        self.configPath = configPath
    }
}

public enum HelperIPCError: LocalizedError {
    case socketCreationFailed(Int32)
    case connectFailed(String)
    case writeFailed
    case readFailed
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .socketCreationFailed(let code):
            return "创建本地通信 Socket 失败 (errno: \(code))"
        case .connectFailed(let msg):
            return "无法连接到 AirNet 特权服务：\(msg)"
        case .writeFailed:
            return "向 AirNet 特权服务发送指令失败"
        case .readFailed:
            return "读取 AirNet 特权服务响应超时或失败"
        case .invalidResponse(let detail):
            return "特权服务返回格式异常：\(detail)"
        }
    }
}

public final class HelperIPCClient: Sendable {
    public let socketPath: String

    public init(socketPath: String = HelperConstants.socketPath) {
        self.socketPath = socketPath
    }

    public func send(_ request: HelperRequest) throws -> HelperResponse {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw HelperIPCError.socketCreationFailed(errno)
        }
        defer { close(fd) }

        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        let pathBytes = Array(socketPath.utf8CString)
        guard pathBytes.count <= maxLen else {
            throw HelperIPCError.connectFailed("Socket 路径过长")
        }
        withUnsafeMutableBytes(of: &addr.sun_path) { rawBuf in
            pathBytes.withUnsafeBytes { src in
                rawBuf.copyMemory(from: src)
            }
        }

        let connectResult = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else {
            let errStr = String(cString: strerror(errno))
            throw HelperIPCError.connectFailed(errStr)
        }

        var payload = try JSONEncoder().encode(request)
        payload.append(0x0A) // newline delimiter

        let sentAll = payload.withUnsafeBytes { buf -> Bool in
            guard let base = buf.baseAddress else { return false }
            var totalSent = 0
            while totalSent < buf.count {
                let n = Darwin.write(fd, base.advanced(by: totalSent), buf.count - totalSent)
                if n <= 0 { return false }
                totalSent += n
            }
            return true
        }
        guard sentAll else {
            throw HelperIPCError.writeFailed
        }

        var responseData = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &buffer, buffer.count)
            if n < 0 {
                throw HelperIPCError.readFailed
            }
            if n == 0 {
                break
            }
            responseData.append(buffer, count: n)
            if buffer[0..<n].contains(0x0A) {
                break
            }
        }

        guard !responseData.isEmpty else {
            throw HelperIPCError.readFailed
        }

        do {
            return try JSONDecoder().decode(HelperResponse.self, from: responseData)
        } catch {
            let raw = String(data: responseData, encoding: .utf8) ?? "<binary>"
            throw HelperIPCError.invalidResponse(raw)
        }
    }

    public func isHelperReachable() -> Bool {
        (try? send(HelperRequest(action: .ping)).ok) == true
    }

    public func status() throws -> HelperResponse {
        try send(HelperRequest(action: .status))
    }

    public func startCore(binaryPath: String, configPath: String, workDir: String, logPath: String) throws -> HelperResponse {
        try send(HelperRequest(
            action: .startCore,
            binaryPath: binaryPath,
            configPath: configPath,
            workDir: workDir,
            logPath: logPath
        ))
    }

    public func stopCore() throws -> HelperResponse {
        try send(HelperRequest(action: .stopCore))
    }
}
