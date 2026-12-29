import Foundation

public struct MihomoVersionResponse: Codable, Equatable, Sendable {
    public let version: String
    public let meta: Bool?
}

public struct MihomoDelayHistory: Codable, Equatable, Sendable {
    public let time: String?
    public let delay: Int
}

public struct MihomoProxyNode: Codable, Equatable, Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let type: String
    public let now: String?
    public let all: [String]?
    public let history: [MihomoDelayHistory]?
    public let udp: Bool?
    public let alive: Bool?

    public var isGroup: Bool {
        let t = type.lowercased()
        return t == "selector" || t == "urltest" || t == "fallback" || t == "loadbalance" || t == "relay"
    }

    public var isSelectable: Bool {
        type.lowercased() == "selector"
    }

    public var latestDelay: Int? {
        guard let last = history?.last, last.delay > 0 else { return nil }
        return last.delay
    }
}

public struct MihomoProxiesResponse: Codable, Equatable, Sendable {
    public let proxies: [String: MihomoProxyNode]
}

public struct MihomoDelayResponse: Codable, Equatable, Sendable {
    public let delay: Int
}

public struct MihomoConnectionMetadata: Codable, Equatable, Sendable {
    public let network: String?
    public let type: String?
    public let sourceIP: String?
    public let destinationIP: String?
    public let sourcePort: String?
    public let destinationPort: String?
    public let host: String?
    public let process: String?
    public let processPath: String?
    public let remoteDestination: String?

    public var effectiveHost: String {
        if let h = host, !h.isEmpty { return h }
        if let ip = destinationIP, !ip.isEmpty { return ip }
        if let rd = remoteDestination, !rd.isEmpty { return rd }
        return "未知目标"
    }
}

public struct MihomoConnection: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let metadata: MihomoConnectionMetadata
    public let upload: Int64
    public let download: Int64
    public let start: String
    public let chains: [String]
    public let rule: String
    public let rulePayload: String

    public var finalOutbound: String {
        chains.first ?? "未知"
    }

    public var primaryGroup: String {
        chains.last ?? finalOutbound
    }

    public var isDirect: Bool {
        chains.contains { $0.uppercased() == "DIRECT" }
    }
}

public struct MihomoConnectionsSnapshot: Codable, Equatable, Sendable {
    public let downloadTotal: Int64
    public let uploadTotal: Int64
    public let connections: [MihomoConnection]?
    public let memory: Int64?
}

public struct MihomoTrafficSample: Codable, Equatable, Sendable {
    public let up: Int64
    public let down: Int64

    public init(up: Int64 = 0, down: Int64 = 0) {
        self.up = up
        self.down = down
    }
}

public struct MihomoRuntimeRule: Codable, Equatable, Identifiable, Sendable {
    public var id: String { "\(type)|\(payload)|\(proxy)" }
    public let type: String
    public let payload: String
    public let proxy: String
}

public struct MihomoRulesResponse: Codable, Equatable, Sendable {
    public let rules: [MihomoRuntimeRule]
}
