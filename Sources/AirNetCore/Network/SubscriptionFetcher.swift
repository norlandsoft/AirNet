import Foundation

public struct DownloadedSubscription: Sendable {
    public let yaml: String
    public let usage: SubscriptionUsage?
    public let nodeCount: Int
    public let ruleCount: Int
    public let proxyGroups: [String]
}

public enum SubscriptionFetchError: LocalizedError {
    case invalidURL
    case badStatusCode(Int)
    case emptyContent
    case invalidYAML(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "订阅链接格式无效，请检查 http:// 或 https:// 地址"
        case .badStatusCode(let code):
            return "拉取订阅失败，服务器返回状态码 \(code)"
        case .emptyContent:
            return "订阅返回内容为空"
        case .invalidYAML(let msg):
            return "订阅内容不是有效的 Clash/Mihomo YAML 配置：\(msg)"
        }
    }
}

public enum SubscriptionFetcher {
    public static func download(from urlString: String) async throws -> DownloadedSubscription {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw SubscriptionFetchError.invalidURL
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        // Use standard Clash-compatible UA so providers return Clash YAML format
        req.setValue("clash-verge/v2.0.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SubscriptionFetchError.badStatusCode(http.statusCode)
        }

        guard let yaml = String(data: data, encoding: .utf8),
              !yaml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SubscriptionFetchError.emptyContent
        }

        let usage: SubscriptionUsage?
        if let http = response as? HTTPURLResponse,
           let header = http.value(forHTTPHeaderField: "subscription-userinfo") {
            usage = SubscriptionUsage.parse(headerValue: header)
        } else {
            usage = nil
        }

        do {
            let meta = try ConfigComposer.inspectMetadata(yaml: yaml)
            return DownloadedSubscription(
                yaml: yaml,
                usage: usage,
                nodeCount: meta.nodeCount,
                ruleCount: meta.ruleCount,
                proxyGroups: meta.proxyGroups
            )
        } catch {
            throw SubscriptionFetchError.invalidYAML(error.localizedDescription)
        }
    }

    public static func loadLocalFile(url: URL) throws -> DownloadedSubscription {
        let yaml = try String(contentsOf: url, encoding: .utf8)
        guard !yaml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SubscriptionFetchError.emptyContent
        }
        do {
            let meta = try ConfigComposer.inspectMetadata(yaml: yaml)
            return DownloadedSubscription(
                yaml: yaml,
                usage: nil,
                nodeCount: meta.nodeCount,
                ruleCount: meta.ruleCount,
                proxyGroups: meta.proxyGroups
            )
        } catch {
            throw SubscriptionFetchError.invalidYAML(error.localizedDescription)
        }
    }
}
