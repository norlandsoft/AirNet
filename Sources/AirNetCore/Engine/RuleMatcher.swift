import Foundation

public enum RuleMatcher {
    /// Evaluates a query (URL, domain, IPv4, or `process:Name`) against the ordered list of active rules.
    public static func evaluate(query: String, rules: [ParsedRule]) -> RuleMatchEvaluation {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return RuleMatchEvaluation(
                query: query,
                normalizedHost: nil,
                matchedRule: nil,
                matchedIndex: nil,
                skippedExternalRulesCount: 0,
                explanation: "请输入域名、网址、IP 或 process:进程名 进行分流测试"
            )
        }

        let lower = trimmed.lowercased()
        var targetProcess: String?
        var targetPort: Int?
        var targetHost: String?
        var targetIPv4: UInt32?

        if lower.hasPrefix("process:") {
            targetProcess = String(trimmed.dropFirst("process:".count)).trimmingCharacters(in: .whitespaces)
        } else if lower.hasPrefix("port:"), let p = Int(trimmed.dropFirst("port:".count).trimmingCharacters(in: .whitespaces)) {
            targetPort = p
        } else {
            // Extract host and optional port from URL or bare host
            var candidate = trimmed
            if candidate.contains("://"), let url = URL(string: candidate) {
                candidate = url.host ?? candidate
                targetPort = url.port ?? (url.scheme?.lowercased() == "https" ? 443 : (url.scheme?.lowercased() == "http" ? 80 : nil))
            } else if candidate.contains("/") {
                if let url = URL(string: "https://\(candidate)"), let host = url.host {
                    candidate = host
                    targetPort = url.port
                }
            }
            if candidate.contains(":"), !candidate.contains("]") {
                let parts = candidate.split(separator: ":", maxSplits: 1)
                if parts.count == 2, let p = Int(parts[1]) {
                    candidate = String(parts[0])
                    targetPort = p
                }
            }
            candidate = candidate.trimmingCharacters(in: CharacterSet(charactersIn: ". \t")).lowercased()
            if let ip = parseIPv4(candidate) {
                targetIPv4 = ip
                targetHost = candidate
            } else if !candidate.contains(".") {
                targetProcess = trimmed
                targetHost = candidate
            } else {
                targetHost = candidate
            }
        }

        var skippedExternal = 0

        for (index, rule) in rules.enumerated() where rule.isEnabled {
            let type = rule.matchType.uppercased()
            let val = rule.value.trimmingCharacters(in: .whitespaces)
            let valLower = val.lowercased()

            var matched = false
            switch type {
            case "DOMAIN":
                if let host = targetHost, host == valLower {
                    matched = true
                }
            case "DOMAIN-SUFFIX":
                if let host = targetHost, host == valLower || host.hasSuffix(".\(valLower)") {
                    matched = true
                }
            case "DOMAIN-KEYWORD":
                if let host = targetHost, !valLower.isEmpty, host.contains(valLower) {
                    matched = true
                }
            case "IP-CIDR":
                if let ip = targetIPv4, ipv4(ip, matchesCIDR: val) {
                    matched = true
                }
            case "PROCESS-NAME":
                if let proc = targetProcess, proc.caseInsensitiveCompare(val) == .orderedSame {
                    matched = true
                }
            case "DST-PORT":
                if let port = targetPort, Int(val) == port {
                    matched = true
                }
            case "MATCH":
                matched = true
            case "RULE-SET", "GEOSITE", "GEOIP", "IP-ASN", "IP-CIDR6":
                skippedExternal += 1
            default:
                break
            }

            if matched {
                var detail = "命中第 \(index + 1) 条规则（\(rule.source.displayLabel)）：\(rule.raw)"
                if skippedExternal > 0 {
                    detail += "（注：此前跳过了 \(skippedExternal) 条需由内核外部规则集/GeoDB 判断的规则）"
                }
                return RuleMatchEvaluation(
                    query: trimmed,
                    normalizedHost: targetHost ?? targetProcess,
                    matchedRule: rule,
                    matchedIndex: index,
                    skippedExternalRulesCount: skippedExternal,
                    explanation: detail
                )
            }
        }

        return RuleMatchEvaluation(
            query: trimmed,
            normalizedHost: targetHost ?? targetProcess,
            matchedRule: nil,
            matchedIndex: nil,
            skippedExternalRulesCount: skippedExternal,
            explanation: "未命中本地可静态判定的规则（已跳过 \(skippedExternal) 条外部规则集/GeoDB 规则）"
        )
    }

    private static func parseIPv4(_ str: String) -> UInt32? {
        let parts = str.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var result: UInt32 = 0
        for part in parts {
            guard let byte = UInt32(part), byte <= 255 else { return nil }
            result = (result << 8) | byte
        }
        return result
    }

    private static func ipv4(_ ip: UInt32, matchesCIDR cidr: String) -> Bool {
        let parts = cidr.split(separator: "/", maxSplits: 1).map(String.init)
        guard let networkIP = parseIPv4(parts[0]) else { return false }
        let prefix = parts.count == 2 ? (Int(parts[1]) ?? 32) : 32
        guard prefix >= 0 && prefix <= 32 else { return false }
        if prefix == 0 { return true }
        let mask: UInt32 = ~UInt32(0) << (32 - prefix)
        return (ip & mask) == (networkIP & mask)
    }
}
