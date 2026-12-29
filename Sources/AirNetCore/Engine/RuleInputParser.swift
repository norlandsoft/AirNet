import Foundation

public struct ParsedRuleInput: Equatable, Sendable {
    public let matchType: RuleMatchType
    public let value: String
    public let suggestedTarget: String?
    public let noResolve: Bool
}

public enum RuleInputParser {
    private static let secondLevelPublicSuffixes: Set<String> = [
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn", "ac.cn",
        "co.uk", "org.uk", "ac.uk", "gov.uk",
        "co.jp", "ne.jp", "or.jp", "ac.jp", "go.jp",
        "com.hk", "org.hk", "edu.hk", "gov.hk",
        "com.tw", "org.tw", "edu.tw", "gov.tw",
        "com.au", "net.au", "org.au",
        "com.sg", "com.br", "co.kr", "co.in"
    ]

    /// Parses a single user input string (URL, domain, wildcard domain, IP, CIDR, process, or raw Clash rule)
    /// into a structured `ParsedRuleInput`.
    public static func parse(
        _ rawInput: String,
        preferRootDomain: Bool = false
    ) -> ParsedRuleInput? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return nil }

        // 1. Explicit Clash rule format: e.g. `DOMAIN-SUFFIX,baidu.com,DIRECT`
        if trimmed.contains(",") {
            let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            if parts.count >= 2, let matchType = RuleMatchType(rawValue: parts[0].uppercased()) {
                let value = parts[1]
                guard !value.isEmpty else { return nil }
                let target = parts.count >= 3 && !parts[2].isEmpty ? parts[2] : nil
                let hasNoResolve = parts.dropFirst(3).contains { $0.lowercased() == "no-resolve" }
                return ParsedRuleInput(
                    matchType: matchType,
                    value: value,
                    suggestedTarget: target,
                    noResolve: hasNoResolve || matchType.supportsNoResolve
                )
            }
        }

        // 2. Explicit prefix helpers: process:, kw:, geoip:, geosite:, port:
        let lower = trimmed.lowercased()
        if lower.hasPrefix("process:") {
            let val = String(trimmed.dropFirst("process:".count)).trimmingCharacters(in: .whitespaces)
            return val.isEmpty ? nil : ParsedRuleInput(matchType: .processName, value: val, suggestedTarget: nil, noResolve: false)
        }
        if lower.hasPrefix("kw:") || lower.hasPrefix("keyword:") {
            let prefixLen = lower.hasPrefix("kw:") ? 3 : 8
            let val = String(trimmed.dropFirst(prefixLen)).trimmingCharacters(in: .whitespaces)
            return val.isEmpty ? nil : ParsedRuleInput(matchType: .domainKeyword, value: val, suggestedTarget: nil, noResolve: false)
        }
        if lower.hasPrefix("geoip:") {
            let val = String(trimmed.dropFirst("geoip:".count)).trimmingCharacters(in: .whitespaces).uppercased()
            return val.isEmpty ? nil : ParsedRuleInput(matchType: .geoIP, value: val, suggestedTarget: nil, noResolve: true)
        }
        if lower.hasPrefix("geosite:") {
            let val = String(trimmed.dropFirst("geosite:".count)).trimmingCharacters(in: .whitespaces).lowercased()
            return val.isEmpty ? nil : ParsedRuleInput(matchType: .geoSite, value: val, suggestedTarget: nil, noResolve: false)
        }
        if lower.hasPrefix("port:") {
            let val = String(trimmed.dropFirst("port:".count)).trimmingCharacters(in: .whitespaces)
            return val.isEmpty ? nil : ParsedRuleInput(matchType: .dstPort, value: val, suggestedTarget: nil, noResolve: false)
        }

        // 3. IPv4 / IPv4 CIDR
        if let cidr = parseIPv4OrCIDR(trimmed) {
            return ParsedRuleInput(matchType: .ipCIDR, value: cidr, suggestedTarget: nil, noResolve: true)
        }

        // 4. IPv6 / IPv6 CIDR (must contain colon and not be a URL scheme)
        if !trimmed.contains("://"), let cidr6 = parseIPv6OrCIDR(trimmed) {
            return ParsedRuleInput(matchType: .ipCIDR6, value: cidr6, suggestedTarget: nil, noResolve: true)
        }

        // 5. URL or host:port or wildcard domain
        var candidate = trimmed
        if candidate.contains("://"), let url = URL(string: candidate), let host = url.host, !host.isEmpty {
            candidate = host
        } else if candidate.contains("/") {
            // e.g. `github.com/org/repo`
            if let url = URL(string: "https://\(candidate)"), let host = url.host, !host.isEmpty {
                candidate = host
            } else {
                candidate = String(candidate.prefix { $0 != "/" })
            }
        }

        // Strip port if host:port
        if candidate.contains(":"), !candidate.contains("]") {
            let parts = candidate.split(separator: ":", maxSplits: 1)
            if parts.count == 2, Int(parts[1]) != nil {
                candidate = String(parts[0])
            }
        }

        // Check again if extracted host is an IP
        if let cidr = parseIPv4OrCIDR(candidate) {
            return ParsedRuleInput(matchType: .ipCIDR, value: cidr, suggestedTarget: nil, noResolve: true)
        }

        // Strip leading wildcard `*.`, `+.`, or `.`
        var wasWildcard = false
        while candidate.hasPrefix("*.") || candidate.hasPrefix("+.") || candidate.hasPrefix(".") {
            wasWildcard = true
            if candidate.hasPrefix("*.") || candidate.hasPrefix("+.") {
                candidate = String(candidate.dropFirst(2))
            } else {
                candidate = String(candidate.dropFirst(1))
            }
        }

        candidate = candidate.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\r\n")).lowercased()
        guard !candidate.isEmpty else { return nil }

        // If it contains no dot and is purely an identifier (e.g. "Safari", "curl", "WeChat"), treat as process name
        if !candidate.contains(".") {
            // Preserve original casing for process names (macOS process names are case-sensitive in mihomo)
            let originalProcess = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
            return ParsedRuleInput(matchType: .processName, value: originalProcess, suggestedTarget: nil, noResolve: false)
        }

        if preferRootDomain && !wasWildcard {
            candidate = extractRootDomain(from: candidate)
        }

        return ParsedRuleInput(
            matchType: .domainSuffix,
            value: candidate,
            suggestedTarget: nil,
            noResolve: false
        )
    }

    /// Parses multi-line batch input (one item per line, ignoring empty lines and `#` comments).
    public static func parseBatch(
        _ text: String,
        target: String,
        preferRootDomain: Bool = false,
        note: String = ""
    ) -> [UserRule] {
        var results: [UserRule] = []
        let lines = text.components(separatedBy: .newlines)
        for line in lines {
            guard let parsed = parse(line, preferRootDomain: preferRootDomain) else { continue }
            results.append(
                UserRule(
                    matchType: parsed.matchType,
                    value: parsed.value,
                    target: parsed.suggestedTarget ?? target,
                    noResolve: parsed.noResolve,
                    isEnabled: true,
                    note: note
                )
            )
        }
        return results
    }

    /// Extracts the registrable root domain (e.g., `api.v2.github.com` -> `github.com`, `www.sina.com.cn` -> `sina.com.cn`).
    public static func extractRootDomain(from host: String) -> String {
        let cleaned = host
            .trimmingCharacters(in: CharacterSet(charactersIn: ". \t\r\n"))
            .lowercased()
        let labels = cleaned.split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return cleaned }

        let lastTwo = "\(labels[labels.count - 2]).\(labels[labels.count - 1])"
        if secondLevelPublicSuffixes.contains(lastTwo), labels.count >= 3 {
            return "\(labels[labels.count - 3]).\(lastTwo)"
        }
        return lastTwo
    }

    public static func parseIPv4OrCIDR(_ input: String) -> String? {
        let parts = input.split(separator: "/", maxSplits: 1).map(String.init)
        let ipStr = parts[0]
        let octets = ipStr.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return nil }
        for octet in octets {
            guard let num = Int(octet), num >= 0, num <= 255 else { return nil }
        }
        if parts.count == 2 {
            guard let prefix = Int(parts[1]), prefix >= 0, prefix <= 32 else { return nil }
            return "\(ipStr)/\(prefix)"
        }
        return "\(ipStr)/32"
    }

    public static func parseIPv6OrCIDR(_ input: String) -> String? {
        let parts = input.split(separator: "/", maxSplits: 1).map(String.init)
        let ipStr = parts[0]
        guard ipStr.contains(":") else { return nil }
        var addr = in6_addr()
        let ok = ipStr.withCString { inet_pton(AF_INET6, $0, &addr) }
        guard ok == 1 else { return nil }
        if parts.count == 2 {
            guard let prefix = Int(parts[1]), prefix >= 0, prefix <= 128 else { return nil }
            return "\(ipStr)/\(prefix)"
        }
        return "\(ipStr)/128"
    }
}
