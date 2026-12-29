import Foundation

public enum RuleMatchType: String, Codable, CaseIterable, Identifiable, Sendable {
    case domainSuffix = "DOMAIN-SUFFIX"
    case domain = "DOMAIN"
    case domainKeyword = "DOMAIN-KEYWORD"
    case ipCIDR = "IP-CIDR"
    case ipCIDR6 = "IP-CIDR6"
    case geoIP = "GEOIP"
    case geoSite = "GEOSITE"
    case processName = "PROCESS-NAME"
    case dstPort = "DST-PORT"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .domainSuffix: return "域名后缀"
        case .domain: return "精确域名"
        case .domainKeyword: return "域名关键词"
        case .ipCIDR: return "IPv4 网段"
        case .ipCIDR6: return "IPv6 网段"
        case .geoIP: return "国家/地区 IP"
        case .geoSite: return "网站分类 (GeoSite)"
        case .processName: return "应用进程名"
        case .dstPort: return "目标端口"
        }
    }

    public var placeholder: String {
        switch self {
        case .domainSuffix: return "例如 github.com（含所有子域名）"
        case .domain: return "例如 api.openai.com"
        case .domainKeyword: return "例如 google"
        case .ipCIDR: return "例如 192.168.0.0/16"
        case .ipCIDR6: return "例如 fc00::/7"
        case .geoIP: return "例如 CN / US / PRIVATE"
        case .geoSite: return "例如 cn / openai / apple"
        case .processName: return "例如 curl / Safari / WeChat"
        case .dstPort: return "例如 443"
        }
    }

    public var supportsNoResolve: Bool {
        switch self {
        case .ipCIDR, .ipCIDR6, .geoIP:
            return true
        default:
            return false
        }
    }
}

public enum RuleCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case whitelist = "DIRECT"
    case proxy = "PROXY"
    case blocklist = "REJECT"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .whitelist: return "直连白名单"
        case .proxy: return "强制代理"
        case .blocklist: return "广告/屏蔽"
        }
    }

    public var subtitle: String {
        switch self {
        case .whitelist: return "命中后不走代理，直接连接（DIRECT）"
        case .proxy: return "命中后强制走代理或指定策略组"
        case .blocklist: return "命中后直接拦截丢弃（REJECT）"
        }
    }

    public var defaultTarget: String {
        rawValue
    }
}

public struct UserRule: Identifiable, Codable, Equatable, Hashable, Sendable {
    public var id: UUID
    public var matchType: RuleMatchType
    public var value: String
    public var target: String
    public var noResolve: Bool
    public var isEnabled: Bool
    public var note: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        matchType: RuleMatchType,
        value: String,
        target: String,
        noResolve: Bool? = nil,
        isEnabled: Bool = true,
        note: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.matchType = matchType
        self.value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        self.target = target.trimmingCharacters(in: .whitespacesAndNewlines)
        self.noResolve = noResolve ?? matchType.supportsNoResolve
        self.isEnabled = isEnabled
        self.note = note
        self.createdAt = createdAt
    }

    public var category: RuleCategory {
        let upper = target.uppercased()
        if upper == "DIRECT" {
            return .whitelist
        } else if upper == "REJECT" || upper == "REJECT-DROP" {
            return .blocklist
        } else {
            return .proxy
        }
    }

    public func clashRuleString(resolvedTarget: String? = nil) -> String {
        let finalTarget = resolvedTarget ?? target
        var parts = [matchType.rawValue, value, finalTarget]
        if matchType.supportsNoResolve && noResolve {
            parts.append("no-resolve")
        }
        return parts.joined(separator: ",")
    }
}

public enum RuleSource: Equatable, Hashable, Sendable {
    case user(UUID)
    case subscription(Int)

    public var isUser: Bool {
        if case .user = self { return true }
        return false
    }

    public var displayLabel: String {
        switch self {
        case .user: return "我的规则"
        case .subscription: return "订阅规则"
        }
    }
}

public struct ParsedRule: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let source: RuleSource
    public let raw: String
    public let matchType: String
    public let value: String
    public let target: String
    public let extra: String?
    public let isEnabled: Bool
    public let note: String

    public init(
        id: String,
        source: RuleSource,
        raw: String,
        matchType: String,
        value: String,
        target: String,
        extra: String? = nil,
        isEnabled: Bool = true,
        note: String = ""
    ) {
        self.id = id
        self.source = source
        self.raw = raw
        self.matchType = matchType
        self.value = value
        self.target = target
        self.extra = extra
        self.isEnabled = isEnabled
        self.note = note
    }

    public static func fromSubscriptionLine(_ line: String, index: Int) -> ParsedRule {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        let matchType = parts.first?.uppercased() ?? "UNKNOWN"
        if matchType == "MATCH" {
            let target = parts.count >= 2 ? parts[1] : "DIRECT"
            return ParsedRule(
                id: "sub-\(index)",
                source: .subscription(index),
                raw: trimmed,
                matchType: "MATCH",
                value: "*",
                target: target
            )
        }
        let value = parts.count >= 2 ? parts[1] : ""
        let target = parts.count >= 3 ? parts[2] : ""
        let extra = parts.count >= 4 ? parts[3...].joined(separator: ",") : nil
        return ParsedRule(
            id: "sub-\(index)",
            source: .subscription(index),
            raw: trimmed,
            matchType: matchType,
            value: value,
            target: target,
            extra: extra
        )
    }

    public static func fromUserRule(_ rule: UserRule, resolvedTarget: String? = nil) -> ParsedRule {
        let finalTarget = resolvedTarget ?? rule.target
        let raw = rule.clashRuleString(resolvedTarget: finalTarget)
        return ParsedRule(
            id: "user-\(rule.id.uuidString)",
            source: .user(rule.id),
            raw: raw,
            matchType: rule.matchType.rawValue,
            value: rule.value,
            target: finalTarget,
            extra: (rule.matchType.supportsNoResolve && rule.noResolve) ? "no-resolve" : nil,
            isEnabled: rule.isEnabled,
            note: rule.note
        )
    }
}

public struct RuleMatchEvaluation: Equatable, Sendable {
    public let query: String
    public let normalizedHost: String?
    public let matchedRule: ParsedRule?
    public let matchedIndex: Int?
    public let skippedExternalRulesCount: Int
    public let explanation: String

    public init(
        query: String,
        normalizedHost: String?,
        matchedRule: ParsedRule?,
        matchedIndex: Int?,
        skippedExternalRulesCount: Int,
        explanation: String
    ) {
        self.query = query
        self.normalizedHost = normalizedHost
        self.matchedRule = matchedRule
        self.matchedIndex = matchedIndex
        self.skippedExternalRulesCount = skippedExternalRulesCount
        self.explanation = explanation
    }
}
