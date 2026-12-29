import Foundation

public struct SubscriptionUsage: Codable, Equatable, Sendable {
    public var upload: Int64
    public var download: Int64
    public var total: Int64
    public var expire: Date?

    public init(upload: Int64 = 0, download: Int64 = 0, total: Int64 = 0, expire: Date? = nil) {
        self.upload = upload
        self.download = download
        self.total = total
        self.expire = expire
    }

    public var used: Int64 {
        upload + download
    }

    public var remaining: Int64 {
        max(0, total - used)
    }

    public var progress: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(used) / Double(total)))
    }

    /// Parses Clash `subscription-userinfo` HTTP header, e.g.:
    /// `upload=123; download=456; total=107374182400; expire=1767225600`
    public static func parse(headerValue: String) -> SubscriptionUsage? {
        var upload: Int64 = 0
        var download: Int64 = 0
        var total: Int64 = 0
        var expire: Date?
        var foundAny = false

        for part in headerValue.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard kv.count == 2 else { continue }
            let key = kv[0].lowercased()
            let val = kv[1]
            switch key {
            case "upload":
                if let n = Int64(val) { upload = n; foundAny = true }
            case "download":
                if let n = Int64(val) { download = n; foundAny = true }
            case "total":
                if let n = Int64(val) { total = n; foundAny = true }
            case "expire":
                if let ts = TimeInterval(val), ts > 0 {
                    expire = Date(timeIntervalSince1970: ts)
                    foundAny = true
                }
            default:
                break
            }
        }
        return foundAny ? SubscriptionUsage(upload: upload, download: download, total: total, expire: expire) : nil
    }
}

public enum ProfileSourceType: String, Codable, Sendable {
    case remote
    case local
    case builtin
}

public struct ProfileItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var sourceType: ProfileSourceType
    public var url: String?
    public var fileName: String
    public var updatedAt: Date?
    public var usage: SubscriptionUsage?
    public var autoUpdateIntervalHours: Int
    public var nodeCount: Int
    public var ruleCount: Int
    public var proxyGroups: [String]

    public init(
        id: UUID = UUID(),
        name: String,
        sourceType: ProfileSourceType,
        url: String? = nil,
        fileName: String? = nil,
        updatedAt: Date? = Date(),
        usage: SubscriptionUsage? = nil,
        autoUpdateIntervalHours: Int = 24,
        nodeCount: Int = 0,
        ruleCount: Int = 0,
        proxyGroups: [String] = []
    ) {
        self.id = id
        self.name = name
        self.sourceType = sourceType
        self.url = url
        self.fileName = fileName ?? "\(id.uuidString).yaml"
        self.updatedAt = updatedAt
        self.usage = usage
        self.autoUpdateIntervalHours = autoUpdateIntervalHours
        self.nodeCount = nodeCount
        self.ruleCount = ruleCount
        self.proxyGroups = proxyGroups
    }
}
