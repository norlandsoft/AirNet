import XCTest
@testable import AirNetCore

final class AirNetCoreTests: XCTestCase {

    func testRuleInputParserURLAndRootDomain() {
        let p1 = RuleInputParser.parse("https://api.v2.github.com/repos/foo?bar=1", preferRootDomain: true)
        XCTAssertEqual(p1?.matchType, .domainSuffix)
        XCTAssertEqual(p1?.value, "github.com")

        let p2 = RuleInputParser.parse("https://www.sina.com.cn/news", preferRootDomain: true)
        XCTAssertEqual(p2?.matchType, .domainSuffix)
        XCTAssertEqual(p2?.value, "sina.com.cn")

        let p3 = RuleInputParser.parse("https://api.openai.com/v1/chat", preferRootDomain: false)
        XCTAssertEqual(p3?.matchType, .domainSuffix)
        XCTAssertEqual(p3?.value, "api.openai.com")

        let p4 = RuleInputParser.parse("*.apple.com", preferRootDomain: true)
        XCTAssertEqual(p4?.matchType, .domainSuffix)
        XCTAssertEqual(p4?.value, "apple.com")
    }

    func testRuleInputParserIPAndProcessAndRawClash() {
        let ip = RuleInputParser.parse("192.168.1.50")
        XCTAssertEqual(ip?.matchType, .ipCIDR)
        XCTAssertEqual(ip?.value, "192.168.1.50/32")
        XCTAssertEqual(ip?.noResolve, true)

        let cidr = RuleInputParser.parse("10.0.0.0/8")
        XCTAssertEqual(cidr?.matchType, .ipCIDR)
        XCTAssertEqual(cidr?.value, "10.0.0.0/8")

        let proc = RuleInputParser.parse("Safari")
        XCTAssertEqual(proc?.matchType, .processName)
        XCTAssertEqual(proc?.value, "Safari")

        let raw = RuleInputParser.parse("DOMAIN-KEYWORD,google,PROXY")
        XCTAssertEqual(raw?.matchType, .domainKeyword)
        XCTAssertEqual(raw?.value, "google")
        XCTAssertEqual(raw?.suggestedTarget, "PROXY")
    }

    func testRuleInputParserBatch() {
        let input = """
        # comment line
        https://www.baidu.com/s?wd=test
        192.168.0.0/16
        WeChat
        """
        let rules = RuleInputParser.parseBatch(input, target: "DIRECT", preferRootDomain: true, note: "批量")
        XCTAssertEqual(rules.count, 3)
        XCTAssertEqual(rules[0].value, "baidu.com")
        XCTAssertEqual(rules[1].value, "192.168.0.0/16")
        XCTAssertEqual(rules[2].matchType, .processName)
        XCTAssertEqual(rules[2].value, "WeChat")
    }

    func testConfigComposerPrependsUserRulesAndMapsProxyGroup() throws {
        let subYAML = """
        proxies:
          - name: HK-01
            type: ss
            server: 1.2.3.4
            port: 443
            cipher: aes-128-gcm
            password: test
        proxy-groups:
          - name: 🚀 节点选择
            type: select
            proxies:
              - HK-01
              - DIRECT
        rules:
          - DOMAIN-SUFFIX,github.com,🚀 节点选择
          - MATCH,🚀 节点选择
        """

        var settings = AppSettings()
        settings.tunEnabled = true
        settings.mixedPort = 7890
        settings.controllerPort = 19090

        let userRules = [
            UserRule(matchType: .domainSuffix, value: "github.com", target: "DIRECT", note: "白名单覆盖订阅"),
            UserRule(matchType: .domainSuffix, value: "openai.com", target: "PROXY", note: "自动映射主代理组"),
            UserRule(matchType: .domainSuffix, value: "disabled.example.com", target: "REJECT", isEnabled: false)
        ]

        let composed = try ConfigComposer.compose(baseYAML: subYAML, settings: settings, userRules: userRules)

        XCTAssertEqual(composed.nodeCount, 1)
        XCTAssertEqual(composed.resolvedDefaultProxyTarget, "🚀 节点选择")
        XCTAssertEqual(composed.effectiveRules.count, 4) // 2 enabled user rules + 2 subscription rules
        XCTAssertEqual(composed.effectiveRules[0].raw, "DOMAIN-SUFFIX,github.com,DIRECT")
        XCTAssertEqual(composed.effectiveRules[1].raw, "DOMAIN-SUFFIX,openai.com,🚀 节点选择")
        XCTAssertTrue(composed.yamlString.contains("auto-route: true"))
        XCTAssertTrue(composed.yamlString.contains("fake-ip"))
    }

    func testRuleMatcherEvaluatesOrderAndCIDR() {
        let rules: [ParsedRule] = [
            ParsedRule.fromUserRule(UserRule(matchType: .domainSuffix, value: "company.com", target: "DIRECT")),
            ParsedRule.fromUserRule(UserRule(matchType: .ipCIDR, value: "10.20.0.0/16", target: "DIRECT")),
            ParsedRule.fromSubscriptionLine("DOMAIN-SUFFIX,company.com,PROXY", index: 0),
            ParsedRule.fromSubscriptionLine("MATCH,PROXY", index: 1)
        ]

        let r1 = RuleMatcher.evaluate(query: "https://git.company.com/team/repo", rules: rules)
        XCTAssertEqual(r1.matchedRule?.target, "DIRECT")
        XCTAssertEqual(r1.matchedRule?.source.isUser, true)
        XCTAssertEqual(r1.matchedIndex, 0)

        let r2 = RuleMatcher.evaluate(query: "10.20.5.99", rules: rules)
        XCTAssertEqual(r2.matchedRule?.target, "DIRECT")
        XCTAssertEqual(r2.matchedIndex, 1)

        let r3 = RuleMatcher.evaluate(query: "example.org", rules: rules)
        XCTAssertEqual(r3.matchedRule?.matchType, "MATCH")
        XCTAssertEqual(r3.matchedRule?.target, "PROXY")
    }

    func testSubscriptionUsageHeaderParsing() {
        let header = "upload=1024; download=2048; total=10240; expire=1798761600"
        let usage = SubscriptionUsage.parse(headerValue: header)
        XCTAssertNotNil(usage)
        XCTAssertEqual(usage?.used, 3072)
        XCTAssertEqual(usage?.remaining, 7168)
        XCTAssertNotNil(usage?.expire)
    }

    func testHelperIPCRoundTripSerialization() throws {
        let req = HelperRequest(
            action: .startCore,
            binaryPath: "/opt/AirNet/Resources/core/mihomo",
            configPath: "/Users/test/config.yaml",
            workDir: "/Users/test/runtime"
        )
        let data = try JSONEncoder().encode(req)
        let decoded = try JSONDecoder().decode(HelperRequest.self, from: data)
        XCTAssertEqual(decoded.action, .startCore)
        XCTAssertEqual(decoded.binaryPath, req.binaryPath)
    }

    func testComposedTUNConfigValidatedByMihomoBinary() throws {
        guard let mihomoPath = StoragePaths.resolveMihomoBinaryPath() else {
            throw XCTSkip("mihomo binary not present")
        }

        var settings = AppSettings()
        settings.tunEnabled = true
        let rules = [
            UserRule(matchType: .domainSuffix, value: "baidu.com", target: "DIRECT", note: "白名单"),
            UserRule(matchType: .ipCIDR, value: "192.168.0.0/16", target: "DIRECT"),
            UserRule(matchType: .processName, value: "Safari", target: "DIRECT")
        ]
        let composed = try ConfigComposer.compose(baseYAML: nil, settings: settings, userRules: rules)

        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("airnet-mihomo-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let cfgURL = tmpDir.appendingPathComponent("config.yaml")
        try composed.yamlString.write(to: cfgURL, atomically: true, encoding: .utf8)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: mihomoPath)
        proc.arguments = ["-d", "/opt/AirNet/Resources/core", "-t", "-f", cfgURL.path]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        try proc.run()
        proc.waitUntilExit()

        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        XCTAssertEqual(proc.terminationStatus, 0, "mihomo -t failed:\n\(out)\nYAML:\n\(composed.yamlString)")
        XCTAssertTrue(out.contains("test is successful"), "Unexpected mihomo output: \(out)")
    }

    @MainActor
    func testActiveNodeInfoResolvesNestedProxyGroups() {
        let store = AirNetStore()
        store.isCoreRunning = true
        store.settings.proxyMode = .rule
        store.proxyGroupNames = ["🚀 节点选择", "♻️ 自动选择"]
        store.resolvedDefaultProxyTarget = "🚀 节点选择"
        store.proxies = [
            "🚀 节点选择": MihomoProxyNode(
                name: "🚀 节点选择",
                type: "Selector",
                now: "♻️ 自动选择",
                all: ["♻️ 自动选择", "🇭🇰 香港 01", "DIRECT"],
                history: nil,
                udp: true,
                alive: true
            ),
            "♻️ 自动选择": MihomoProxyNode(
                name: "♻️ 自动选择",
                type: "URLTest",
                now: "🇭🇰 香港 01",
                all: ["🇭🇰 香港 01", "🇯🇵 日本 01"],
                history: nil,
                udp: true,
                alive: true
            ),
            "🇭🇰 香港 01": MihomoProxyNode(
                name: "🇭🇰 香港 01",
                type: "Vless",
                now: nil,
                all: nil,
                history: [MihomoDelayHistory(time: nil, delay: 48)],
                udp: true,
                alive: true
            )
        ]

        let info = store.activeNodeInfo
        XCTAssertNotNil(info)
        XCTAssertEqual(info?.primaryGroup, "🚀 节点选择")
        XCTAssertEqual(info?.selectedInGroup, "♻️ 自动选择")
        XCTAssertEqual(info?.resolvedNodeName, "🇭🇰 香港 01")
        XCTAssertEqual(info?.chain, ["🚀 节点选择", "♻️ 自动选择", "🇭🇰 香港 01"])
        XCTAssertEqual(info?.nodeType, "Vless")
        XCTAssertEqual(info?.delay, 48)
        XCTAssertEqual(info?.isGroupSelectable, true)
    }
}
