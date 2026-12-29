import Foundation
import Yams

public struct ComposedConfig: Sendable {
    public let yamlString: String
    public let proxyGroupNames: [String]
    public let nodeCount: Int
    public let subscriptionRules: [ParsedRule]
    public let effectiveRules: [ParsedRule]
    public let resolvedDefaultProxyTarget: String
}

public enum ConfigComposerError: LocalizedError {
    case invalidYAMLRoot
    case serializationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidYAMLRoot:
            return "配置文件根节点不是有效的 YAML 对象"
        case .serializationFailed:
            return "无法序列化合并后的 YAML 配置"
        }
    }
}

public enum ConfigComposer {
    /// Generates a minimal valid mihomo config when no subscription profile is loaded yet.
    public static let minimalBaseYAML: String = """
    proxies: []
    proxy-groups:
      - name: PROXY
        type: select
        proxies:
          - DIRECT
    rules:
      - MATCH,DIRECT
    """

    /// Composes the final runtime mihomo YAML by combining:
    /// 1. The active subscription YAML (preserving proxies, proxy-groups, providers, etc.)
    /// 2. AirNet runtime settings (ports, controller, mode, TUN, safe DNS)
    /// 3. User custom rules prepended with highest priority above subscription rules
    public static func compose(
        baseYAML: String?,
        settings: AppSettings,
        userRules: [UserRule]
    ) throws -> ComposedConfig {
        let sourceYAML = (baseYAML?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? baseYAML!
            : minimalBaseYAML

        let loaded = try Yams.load(yaml: sourceYAML)
        guard var root = loaded as? [String: Any] else {
            throw ConfigComposerError.invalidYAMLRoot
        }

        // Extract proxy group names and node count for UI & target resolution
        let rawProxies = root["proxies"] as? [[String: Any]] ?? []
        let rawGroups = root["proxy-groups"] as? [[String: Any]] ?? []
        let groupNames: [String] = rawGroups.compactMap { $0["name"] as? String }
        let validTargets: Set<String> = Set(groupNames + ["DIRECT", "REJECT", "REJECT-DROP", "PASS"])

        let resolvedDefaultTarget = resolveDefaultProxyTarget(
            preferred: settings.defaultProxyTarget,
            rawGroups: rawGroups,
            groupNames: groupNames
        )

        // Parse original subscription rules
        let rawSubRules = (root["rules"] as? [Any])?.compactMap { $0 as? String } ?? []
        let subscriptionRules = rawSubRules.enumerated().map { idx, line in
            ParsedRule.fromSubscriptionLine(line, index: idx)
        }

        // Build prepended user rules
        let enabledUserRules = userRules.filter(\.isEnabled)
        var userRuleStrings: [String] = []
        var effectiveUserParsed: [ParsedRule] = []

        for rule in enabledUserRules {
            let finalTarget: String
            if validTargets.contains(rule.target) {
                finalTarget = rule.target
            } else if rule.target.uppercased() == "PROXY" {
                finalTarget = resolvedDefaultTarget
            } else {
                // Keep explicit node name if it exists in proxies, otherwise fallback safely
                let proxyNames = Set(rawProxies.compactMap { $0["name"] as? String })
                if proxyNames.contains(rule.target) {
                    finalTarget = rule.target
                } else {
                    finalTarget = resolvedDefaultTarget
                }
            }
            let clashLine = rule.clashRuleString(resolvedTarget: finalTarget)
            userRuleStrings.append(clashLine)
            effectiveUserParsed.append(ParsedRule.fromUserRule(rule, resolvedTarget: finalTarget))
        }

        // Combine rules: user rules ALWAYS come first
        var combinedRules = userRuleStrings
        combinedRules.append(contentsOf: rawSubRules)
        if combinedRules.isEmpty {
            combinedRules.append("MATCH,DIRECT")
        }
        root["rules"] = combinedRules

        // Inject core runtime settings
        root["mixed-port"] = settings.mixedPort
        root["allow-lan"] = settings.allowLan
        root["bind-address"] = settings.allowLan ? "*" : "127.0.0.1"
        root["mode"] = settings.proxyMode.rawValue
        root["log-level"] = settings.logLevel
        root["ipv6"] = settings.ipv6
        root["external-controller"] = "127.0.0.1:\(settings.controllerPort)"
        root["secret"] = settings.controllerSecret
        root["unified-delay"] = true
        root["tcp-concurrent"] = true
        root["find-process-mode"] = "strict"
        root["global-client-fingerprint"] = root["global-client-fingerprint"] ?? "chrome"

        var profileBlock = root["profile"] as? [String: Any] ?? [:]
        profileBlock["store-selected"] = true
        profileBlock["store-fake-ip"] = true
        root["profile"] = profileBlock

        // Configure TUN and DNS
        if settings.tunEnabled {
            root["tun"] = [
                "enable": true,
                "stack": settings.tunStack.rawValue,
                "auto-route": settings.tunAutoRoute,
                "auto-detect-interface": true,
                "strict-route": settings.tunStrictRoute,
                "dns-hijack": settings.tunDnsHijack,
                "mtu": 1500
            ] as [String: Any]

            root["dns"] = buildTunDNSConfig(existing: root["dns"] as? [String: Any], settings: settings)
        } else {
            root["tun"] = ["enable": false]
        }

        let dumped = try Yams.dump(object: root, allowUnicode: true)
        guard !dumped.isEmpty else {
            throw ConfigComposerError.serializationFailed
        }

        let effectiveRules = effectiveUserParsed + subscriptionRules

        return ComposedConfig(
            yamlString: dumped,
            proxyGroupNames: groupNames,
            nodeCount: rawProxies.count,
            subscriptionRules: subscriptionRules,
            effectiveRules: effectiveRules,
            resolvedDefaultProxyTarget: resolvedDefaultTarget
        )
    }

    /// Inspects a subscription YAML to extract metadata without rewriting it.
    public static func inspectMetadata(yaml: String) throws -> (nodeCount: Int, ruleCount: Int, proxyGroups: [String]) {
        let loaded = try Yams.load(yaml: yaml)
        guard let root = loaded as? [String: Any] else {
            throw ConfigComposerError.invalidYAMLRoot
        }
        let rawProxies = root["proxies"] as? [[String: Any]] ?? []
        let rawGroups = root["proxy-groups"] as? [[String: Any]] ?? []
        let rawRules = root["rules"] as? [Any] ?? []
        let groupNames = rawGroups.compactMap { $0["name"] as? String }
        return (rawProxies.count, rawRules.count, groupNames)
    }

    private static func resolveDefaultProxyTarget(
        preferred: String,
        rawGroups: [[String: Any]],
        groupNames: [String]
    ) -> String {
        if groupNames.contains(preferred) {
            return preferred
        }
        // Common default selector names in subscriptions
        let commonNames = ["PROXY", "Proxy", "🚀 节点选择", "节点选择", "🔰 节点选择", "Select", "Auto"]
        for candidate in commonNames where groupNames.contains(candidate) {
            return candidate
        }
        // Otherwise pick first `select` group
        for group in rawGroups {
            if let type = group["type"] as? String, type.lowercased() == "select",
               let name = group["name"] as? String {
                return name
            }
        }
        return groupNames.first ?? "DIRECT"
    }

    private static func buildTunDNSConfig(existing: [String: Any]?, settings: AppSettings) -> [String: Any] {
        var dns = existing ?? [:]
        dns["enable"] = true
        dns["ipv6"] = settings.ipv6
        dns["listen"] = dns["listen"] ?? "0.0.0.0:1053"
        dns["enhanced-mode"] = "fake-ip"
        dns["fake-ip-range"] = dns["fake-ip-range"] ?? "198.18.0.1/16"

        let existingFilters = (dns["fake-ip-filter"] as? [String]) ?? []
        var mergedFilters = existingFilters
        for filter in settings.fakeIPFilter where !mergedFilters.contains(filter) {
            mergedFilters.append(filter)
        }
        dns["fake-ip-filter"] = mergedFilters

        if dns["default-nameserver"] == nil {
            dns["default-nameserver"] = ["223.5.5.5", "119.29.29.29", "1.1.1.1"]
        }
        if dns["nameserver"] == nil {
            dns["nameserver"] = [
                "https://dns.alidns.com/dns-query",
                "https://doh.pub/dns-query"
            ]
        }
        if dns["fallback"] == nil {
            dns["fallback"] = [
                "https://1.1.1.1/dns-query",
                "https://8.8.8.8/dns-query"
            ]
        }
        return dns
    }
}
