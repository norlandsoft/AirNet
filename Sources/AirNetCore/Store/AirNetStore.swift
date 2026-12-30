import Foundation
import Observation

private struct ProfilesIndexDocument: Codable {
    var activeProfileID: UUID?
    var profiles: [ProfileItem]
}

public struct ActiveNodeInfo: Equatable, Sendable {
    public let primaryGroup: String?
    public let selectedInGroup: String
    public let resolvedNodeName: String
    public let chain: [String]
    public let nodeType: String
    public let delay: Int?
    public let isDirect: Bool
    public let isReject: Bool
    public let selectableNodes: [String]
    public let isGroupSelectable: Bool
}

@MainActor
@Observable
public final class AirNetStore {
    // Persistent state
    public var settings: AppSettings = AppSettings()
    public var userRules: [UserRule] = []
    public var profiles: [ProfileItem] = []
    public var activeProfileID: UUID?

    // Core & system runtime state
    public var isCoreRunning: Bool = false
    public var coreVersion: String = "未启动"
    public var coreBinaryPath: String?
    public var isHelperInstalled: Bool = false
    public var helperVersion: String?
    public var isBusy: Bool = false

    // Composed config & rule inspection state
    public var proxyGroupNames: [String] = ["PROXY"]
    public var resolvedDefaultProxyTarget: String = "PROXY"
    public var subscriptionRules: [ParsedRule] = []
    public var effectiveRules: [ParsedRule] = []

    // Live telemetry from mihomo
    public var proxies: [String: MihomoProxyNode] = [:]
    public var connections: [MihomoConnection] = []
    public var uploadTotal: Int64 = 0
    public var downloadTotal: Int64 = 0
    public var currentTraffic: MihomoTrafficSample = MihomoTrafficSample()
    public var trafficHistory: [MihomoTrafficSample] = Array(repeating: MihomoTrafficSample(), count: 30)
    public var testingNodeNames: Set<String> = []

    // Feedback banners
    public var lastError: String?
    public var toastMessage: String?

    private let coreManager: CoreProcessManager
    private let helperClient: HelperIPCClient
    private var trafficTask: Task<Void, Never>?
    private var pollingTask: Task<Void, Never>?
    private var toastDismissTask: Task<Void, Never>?
    private var hasBootstrapped: Bool = false

    public init() {
        let client = HelperIPCClient()
        self.helperClient = client
        self.coreManager = CoreProcessManager(helperClient: client)

        try? StoragePaths.ensureDirectories()
        loadPersistedState()
        refreshEnvironmentStatus()
        _ = try? rebuildRuntimeConfigOnly()
    }

    public var activeProfile: ProfileItem? {
        profiles.first { $0.id == activeProfileID }
    }

    public var availableRuleTargets: [String] {
        var targets = ["DIRECT", "REJECT"]
        if !proxyGroupNames.contains("PROXY") {
            targets.append("PROXY")
        }
        for group in proxyGroupNames where !targets.contains(group) {
            targets.append(group)
        }
        return targets
    }

    public var selectableProxyGroups: [MihomoProxyNode] {
        let ordered = proxyGroupNames.compactMap { proxies[$0] }.filter(\.isGroup)
        if !ordered.isEmpty {
            return ordered
        }
        return proxies.values
            .filter { $0.isGroup && $0.name != "GLOBAL" }
            .sorted { $0.name < $1.name }
    }

    /// Resolves the currently active outbound node, following nested proxy groups to the final leaf node.
    public var activeNodeInfo: ActiveNodeInfo? {
        guard isCoreRunning else { return nil }

        if settings.proxyMode == .direct {
            return ActiveNodeInfo(
                primaryGroup: nil,
                selectedInGroup: "DIRECT",
                resolvedNodeName: "DIRECT（全局直连）",
                chain: ["DIRECT"],
                nodeType: "Direct",
                delay: nil,
                isDirect: true,
                isReject: false,
                selectableNodes: [],
                isGroupSelectable: false
            )
        }

        let entryGroup: MihomoProxyNode?
        if settings.proxyMode == .global, let globalGroup = proxies["GLOBAL"] {
            entryGroup = globalGroup
        } else if let resolvedGroup = proxies[resolvedDefaultProxyTarget], resolvedGroup.isGroup {
            entryGroup = resolvedGroup
        } else {
            entryGroup = selectableProxyGroups.first
        }

        guard let group = entryGroup else { return nil }

        let firstSelection = group.now ?? group.all?.first ?? "DIRECT"
        var chain: [String] = [group.name]
        var currentName = firstSelection
        var visited: Set<String> = [group.name]

        while !visited.contains(currentName) {
            visited.insert(currentName)
            chain.append(currentName)
            if let nextNode = proxies[currentName], nextNode.isGroup, let nextNow = nextNode.now, !nextNow.isEmpty {
                currentName = nextNow
            } else {
                break
            }
        }

        let leafNode = proxies[currentName]
        let upper = currentName.uppercased()
        return ActiveNodeInfo(
            primaryGroup: group.name,
            selectedInGroup: firstSelection,
            resolvedNodeName: currentName,
            chain: chain,
            nodeType: leafNode?.type ?? (upper == "DIRECT" ? "Direct" : (upper == "REJECT" ? "Reject" : "Proxy")),
            delay: leafNode?.latestDelay,
            isDirect: upper == "DIRECT",
            isReject: upper == "REJECT" || upper == "REJECT-DROP",
            selectableNodes: group.all ?? [],
            isGroupSelectable: group.isSelectable
        )
    }

    public func makeClient() -> MihomoClient {
        MihomoClient(port: settings.controllerPort, secret: settings.controllerSecret)
    }

    // MARK: - Lifecycle

    public func bootstrapOnLaunch() async {
        guard !hasBootstrapped else {
            refreshEnvironmentStatus()
            if isCoreRunning {
                await refreshLiveData()
            }
            return
        }
        hasBootstrapped = true
        refreshEnvironmentStatus()
        // Restore any stale TUN DNS backup left over from a crash if TUN is off
        if !settings.tunEnabled {
            SystemProxyManager.shared.restoreTunDNSIfNeeded(helperClient: isHelperInstalled ? helperClient : nil)
        }
        if settings.autoStartCore {
            await startCore()
        }
    }

    public func refreshEnvironmentStatus() {
        coreBinaryPath = StoragePaths.resolveMihomoBinaryPath()
        if let status = coreManager.helperStatus(), status.ok {
            isHelperInstalled = true
            helperVersion = status.version ?? HelperConstants.helperVersion
        } else {
            isHelperInstalled = false
            helperVersion = nil
        }
    }

    public func startCore() async {
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            try rebuildRuntimeConfigOnly()

            // If TUN was enabled in settings but helper is not installed yet, gracefully fall back
            if settings.tunEnabled && !coreManager.isHelperReachable {
                settings.tunEnabled = false
                persistSettings()
                try rebuildRuntimeConfigOnly()
                lastError = "未检测到 AirNet 特权服务，已自动以普通模式启动。如需 TUN 模式请在设置中一键安装特权服务。"
            }

            try coreManager.start(
                configPath: StoragePaths.runtimeConfigFile.path,
                workDir: StoragePaths.runtimeDir.path,
                tunEnabled: settings.tunEnabled
            )

            if settings.tunEnabled && settings.tunDnsTakeover {
                SystemProxyManager.shared.applyTunDNSIfNeeded(helperClient: helperClient)
            }

            // Wait briefly for mihomo HTTP controller to become ready
            let ready = await waitForCoreReady(timeoutSeconds: 6.0)
            if ready {
                isCoreRunning = true
                if settings.systemProxyEnabled {
                    try? SystemProxyManager.shared.enableSystemProxy(
                        port: settings.mixedPort,
                        bypassDomains: settings.systemProxyBypassDomains
                    )
                }
                startLiveLoops()
                await refreshLiveData()
                showToast(settings.tunEnabled ? "内核已启动（TUN 模式）" : "内核已启动")
            } else {
                isCoreRunning = false
                lastError = "内核进程已拉起，但控制接口未就绪，请检查日志：\(StoragePaths.mihomoLogFile.path)"
            }
        } catch {
            isCoreRunning = false
            lastError = error.localizedDescription
        }
    }

    public func stopCore() async {
        stopLiveLoops()
        if settings.tunEnabled {
            SystemProxyManager.shared.restoreTunDNSIfNeeded(helperClient: isHelperInstalled ? helperClient : nil)
        }
        if settings.systemProxyEnabled {
            SystemProxyManager.shared.disableSystemProxy()
        }
        coreManager.stop()
        isCoreRunning = false
        coreVersion = "未启动"
        currentTraffic = MihomoTrafficSample()
        connections = []
        showToast("内核已停止")
    }

    public func restartCore() async {
        await stopCore()
        try? await Task.sleep(for: .milliseconds(250))
        await startCore()
    }

    public func cleanupOnQuit() {
        stopLiveLoops()
        if settings.restoreSystemProxyOnQuit {
            SystemProxyManager.shared.disableSystemProxy()
        }
        if settings.tunEnabled {
            SystemProxyManager.shared.restoreTunDNSIfNeeded(helperClient: isHelperInstalled ? helperClient : nil)
        }
        coreManager.stop()
    }

    // MARK: - System Proxy & TUN & Mode

    public func setSystemProxy(enabled: Bool) async {
        settings.systemProxyEnabled = enabled
        persistSettings()
        if enabled {
            if !isCoreRunning {
                await startCore()
            }
            do {
                try SystemProxyManager.shared.enableSystemProxy(
                    port: settings.mixedPort,
                    bypassDomains: settings.systemProxyBypassDomains
                )
                showToast("已开启 macOS 系统代理（127.0.0.1:\(settings.mixedPort)）")
            } catch {
                lastError = error.localizedDescription
            }
        } else {
            SystemProxyManager.shared.disableSystemProxy()
            showToast("已关闭系统代理")
        }
    }

    public func setTunMode(enabled: Bool) async {
        if enabled {
            refreshEnvironmentStatus()
            if !isHelperInstalled {
                lastError = "开启 TUN 模式需要先安装 AirNet 特权服务（请点击「安装特权服务」授权一次）"
                return
            }
            settings.tunEnabled = true
            persistSettings()
            await restartCore()
        } else {
            settings.tunEnabled = false
            persistSettings()
            SystemProxyManager.shared.restoreTunDNSIfNeeded(helperClient: isHelperInstalled ? helperClient : nil)
            await restartCore()
        }
    }

    public func installPrivilegedHelper() async {
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            try coreManager.installPrivilegedHelper()
            // Wait briefly for LaunchDaemon socket to come up
            for _ in 0..<15 {
                try? await Task.sleep(for: .milliseconds(200))
                if coreManager.isHelperReachable { break }
            }
            refreshEnvironmentStatus()
            if isHelperInstalled {
                showToast("AirNet 特权服务安装成功，现在可以免密切换 TUN 模式")
            } else {
                lastError = "安装命令已执行，但未检测到特权服务监听，请查看 /var/log/airnet-helper.log"
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func uninstallPrivilegedHelper() async {
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        if settings.tunEnabled {
            settings.tunEnabled = false
            persistSettings()
            SystemProxyManager.shared.restoreTunDNSIfNeeded(helperClient: helperClient)
        }
        coreManager.stop()
        do {
            try coreManager.uninstallPrivilegedHelper()
            refreshEnvironmentStatus()
            showToast("已卸载 AirNet 特权服务")
            await startCore()
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func setProxyMode(_ mode: ProxyMode) async {
        settings.proxyMode = mode
        persistSettings()
        if isCoreRunning {
            do {
                try await makeClient().patchMode(mode)
                _ = try? rebuildRuntimeConfigOnly()
                showToast("已切换到「\(mode.displayName)」")
            } catch {
                lastError = error.localizedDescription
            }
        }
    }

    public func updateSettings(_ mutate: (inout AppSettings) -> Void, restartRequired: Bool = false) async {
        mutate(&settings)
        persistSettings()
        if restartRequired {
            await restartCore()
        } else {
            await applyConfigChange(toast: "设置已保存并生效")
        }
    }

    // MARK: - Whitelist & Rules CRUD (Core UX!)

    @discardableResult
    public func quickAddRule(
        input: String,
        category: RuleCategory,
        targetOverride: String? = nil,
        preferRootDomain: Bool = false,
        note: String = ""
    ) async -> Bool {
        guard let parsed = RuleInputParser.parse(input, preferRootDomain: preferRootDomain) else {
            lastError = "无法识别输入内容「\(input)」，请输入域名、网址、IP 或进程名"
            return false
        }
        let target = targetOverride ?? parsed.suggestedTarget ?? (category == .proxy ? resolvedDefaultProxyTarget : category.defaultTarget)

        // Avoid exact duplicate at same matchType + value: update existing instead of creating noise
        if let idx = userRules.firstIndex(where: {
            $0.matchType == parsed.matchType && $0.value.caseInsensitiveCompare(parsed.value) == .orderedSame
        }) {
            userRules[idx].target = target
            userRules[idx].isEnabled = true
            if !note.isEmpty { userRules[idx].note = note }
            let updated = userRules.remove(at: idx)
            userRules.insert(updated, at: 0)
        } else {
            let newRule = UserRule(
                matchType: parsed.matchType,
                value: parsed.value,
                target: target,
                noResolve: parsed.noResolve,
                isEnabled: true,
                note: note
            )
            userRules.insert(newRule, at: 0)
        }

        persistRules()
        await applyConfigChange(toast: "已添加：\(parsed.value) → \(target)")
        return true
    }

    public func quickAddBatch(
        text: String,
        target: String,
        preferRootDomain: Bool = false,
        note: String = ""
    ) async -> Int {
        let parsed = RuleInputParser.parseBatch(text, target: target, preferRootDomain: preferRootDomain, note: note)
        guard !parsed.isEmpty else { return 0 }

        var addedCount = 0
        for rule in parsed.reversed() {
            let exists = userRules.contains {
                $0.matchType == rule.matchType && $0.value.caseInsensitiveCompare(rule.value) == .orderedSame
            }
            if !exists {
                userRules.insert(rule, at: 0)
                addedCount += 1
            }
        }
        if addedCount > 0 {
            persistRules()
            await applyConfigChange(toast: "批量添加了 \(addedCount) 条规则")
        }
        return addedCount
    }

    public func addRule(_ rule: UserRule, insertAtTop: Bool = true) async {
        if insertAtTop {
            userRules.insert(rule, at: 0)
        } else {
            userRules.append(rule)
        }
        persistRules()
        await applyConfigChange(toast: "规则已添加：\(rule.value) → \(rule.target)")
    }

    public func updateRule(_ rule: UserRule) async {
        guard let idx = userRules.firstIndex(where: { $0.id == rule.id }) else { return }
        userRules[idx] = rule
        persistRules()
        await applyConfigChange(toast: "规则已更新")
    }

    public func deleteRule(id: UUID) async {
        userRules.removeAll { $0.id == id }
        persistRules()
        await applyConfigChange(toast: "已删除规则")
    }

    public func toggleRule(id: UUID) async {
        guard let idx = userRules.firstIndex(where: { $0.id == id }) else { return }
        userRules[idx].isEnabled.toggle()
        persistRules()
        await applyConfigChange(toast: userRules[idx].isEnabled ? "已启用规则" : "已暂停规则")
    }

    public func moveRules(from source: IndexSet, to destination: Int) async {
        // Manual array move (avoids importing SwiftUI in AirNetCore)
        let moving = source.sorted().map { userRules[$0] }
        for index in source.sorted(by: >) {
            userRules.remove(at: index)
        }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        let clamped = max(0, min(adjustedDest, userRules.count))
        userRules.insert(contentsOf: moving, at: clamped)

        persistRules()
        await applyConfigChange(toast: "规则优先级顺序已更新")
    }

    /// One-click rule creation directly from a live connection!
    public func addRuleFromConnection(
        _ conn: MihomoConnection,
        category: RuleCategory,
        useRootDomain: Bool = true
    ) async {
        let host = conn.metadata.effectiveHost
        let ok = await quickAddRule(
            input: host,
            category: category,
            preferRootDomain: useRootDomain,
            note: conn.metadata.process.map { "来自 \($0)" } ?? "来自实时连接"
        )
        if ok && isCoreRunning {
            try? await makeClient().closeConnection(id: conn.id)
            await refreshConnections()
        }
    }

    public func testRuleMatch(query: String) -> RuleMatchEvaluation {
        RuleMatcher.evaluate(query: query, rules: effectiveRules)
    }

    // MARK: - Proxies & Connections

    public func selectNode(group: String, node: String) async {
        guard isCoreRunning else { return }
        do {
            try await makeClient().selectProxy(group: group, node: node)
            await refreshProxies()
            showToast("\(group) → \(node)")
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func testNodeDelay(name: String) async {
        guard isCoreRunning else { return }
        testingNodeNames.insert(name)
        defer { testingNodeNames.remove(name) }
        _ = try? await makeClient().testProxyDelay(name: name)
        await refreshProxies()
    }

    public func testGroupDelays(group: String) async {
        guard isCoreRunning, let nodes = proxies[group]?.all else { return }
        let targets = nodes.filter { $0 != "DIRECT" && $0 != "REJECT" }
        for node in targets {
            testingNodeNames.insert(node)
        }

        let client = makeClient()
        await withTaskGroup(of: Void.self) { taskGroup in
            for node in targets {
                taskGroup.addTask {
                    _ = try? await client.testProxyDelay(name: node)
                }
            }
        }

        for node in targets {
            testingNodeNames.remove(node)
        }
        await refreshProxies()
        showToast("已完成「\(group)」延迟测试")
    }

    public func closeConnection(id: String) async {
        guard isCoreRunning else { return }
        try? await makeClient().closeConnection(id: id)
        await refreshConnections()
    }

    public func closeAllConnections() async {
        guard isCoreRunning else { return }
        try? await makeClient().closeAllConnections()
        await refreshConnections()
        showToast("已断开全部活跃连接")
    }

    // MARK: - Profiles / Subscriptions

    public func addRemoteProfile(name: String, url: String) async -> Bool {
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            let downloaded = try await SubscriptionFetcher.download(from: url)
            let item = ProfileItem(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "新建订阅" : name,
                sourceType: .remote,
                url: url.trimmingCharacters(in: .whitespacesAndNewlines),
                updatedAt: Date(),
                usage: downloaded.usage,
                nodeCount: downloaded.nodeCount,
                ruleCount: downloaded.ruleCount,
                proxyGroups: downloaded.proxyGroups
            )
            let dest = StoragePaths.profileFileURL(fileName: item.fileName)
            try downloaded.yaml.write(to: dest, atomically: true, encoding: .utf8)
            profiles.append(item)
            activeProfileID = item.id
            persistProfiles()
            await applyConfigChange(toast: "订阅「\(item.name)」导入成功（\(item.nodeCount) 个节点）")
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    public func importLocalProfile(name: String, fileURL: URL) async -> Bool {
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            let loaded = try SubscriptionFetcher.loadLocalFile(url: fileURL)
            let finalName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? fileURL.deletingPathExtension().lastPathComponent
                : name
            let item = ProfileItem(
                name: finalName,
                sourceType: .local,
                url: nil,
                updatedAt: Date(),
                usage: nil,
                nodeCount: loaded.nodeCount,
                ruleCount: loaded.ruleCount,
                proxyGroups: loaded.proxyGroups
            )
            let dest = StoragePaths.profileFileURL(fileName: item.fileName)
            try loaded.yaml.write(to: dest, atomically: true, encoding: .utf8)
            profiles.append(item)
            activeProfileID = item.id
            persistProfiles()
            await applyConfigChange(toast: "已导入本地配置「\(item.name)」")
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    public func refreshProfile(id: UUID) async {
        guard let idx = profiles.firstIndex(where: { $0.id == id }),
              let url = profiles[idx].url else {
            return
        }
        isBusy = true
        lastError = nil
        defer { isBusy = false }

        do {
            let downloaded = try await SubscriptionFetcher.download(from: url)
            let dest = StoragePaths.profileFileURL(fileName: profiles[idx].fileName)
            try downloaded.yaml.write(to: dest, atomically: true, encoding: .utf8)
            profiles[idx].updatedAt = Date()
            profiles[idx].usage = downloaded.usage
            profiles[idx].nodeCount = downloaded.nodeCount
            profiles[idx].ruleCount = downloaded.ruleCount
            profiles[idx].proxyGroups = downloaded.proxyGroups
            persistProfiles()
            if activeProfileID == id {
                await applyConfigChange(toast: "订阅「\(profiles[idx].name)」已更新（你的个人规则不受影响）")
            } else {
                showToast("订阅「\(profiles[idx].name)」已更新")
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func selectProfile(id: UUID) async {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeProfileID = id
        persistProfiles()
        await applyConfigChange(toast: "已切换配置：\(activeProfile?.name ?? "")")
    }

    public func deleteProfile(id: UUID) async {
        guard let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        let removed = profiles.remove(at: idx)
        try? FileManager.default.removeItem(at: StoragePaths.profileFileURL(fileName: removed.fileName))
        if activeProfileID == id {
            activeProfileID = profiles.first?.id
        }
        persistProfiles()
        await applyConfigChange(toast: "已删除配置「\(removed.name)」")
    }

    // MARK: - Internal Composition & Reload

    @discardableResult
    private func rebuildRuntimeConfigOnly() throws -> ComposedConfig {
        try StoragePaths.ensureDirectories()
        var baseYAML: String?
        if let active = activeProfile {
            let url = StoragePaths.profileFileURL(fileName: active.fileName)
            baseYAML = try? String(contentsOf: url, encoding: .utf8)
        }

        let composed = try ConfigComposer.compose(
            baseYAML: baseYAML,
            settings: settings,
            userRules: userRules
        )
        try composed.yamlString.write(to: StoragePaths.runtimeConfigFile, atomically: true, encoding: .utf8)

        self.proxyGroupNames = composed.proxyGroupNames.isEmpty ? ["PROXY"] : composed.proxyGroupNames
        self.resolvedDefaultProxyTarget = composed.resolvedDefaultProxyTarget
        self.subscriptionRules = composed.subscriptionRules
        self.effectiveRules = composed.effectiveRules
        return composed
    }

    private func applyConfigChange(toast: String?) async {
        do {
            try rebuildRuntimeConfigOnly()
            if isCoreRunning {
                try await makeClient().reloadConfig(path: StoragePaths.runtimeConfigFile.path)
                await refreshProxies()
            }
            if let toast { showToast(toast) }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func waitForCoreReady(timeoutSeconds: Double) async -> Bool {
        let client = makeClient()
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if let ver = try? await client.fetchVersion() {
                coreVersion = ver.version
                return true
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    private func startLiveLoops() {
        stopLiveLoops()
        let client = makeClient()

        trafficTask = Task { [weak self] in
            for await sample in client.streamTraffic() {
                guard let self, !Task.isCancelled else { break }
                self.currentTraffic = sample
                self.trafficHistory.append(sample)
                if self.trafficHistory.count > 40 {
                    self.trafficHistory.removeFirst(self.trafficHistory.count - 40)
                }
            }
        }

        pollingTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.refreshConnections()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func stopLiveLoops() {
        trafficTask?.cancel()
        trafficTask = nil
        pollingTask?.cancel()
        pollingTask = nil
    }

    public func refreshLiveData() async {
        await refreshProxies()
        await refreshConnections()
    }

    public func refreshProxies() async {
        guard isCoreRunning else { return }
        if let dict = try? await makeClient().fetchProxies() {
            proxies = dict
        }
    }

    public func refreshConnections() async {
        guard isCoreRunning else { return }
        if let snap = try? await makeClient().fetchConnections() {
            connections = snap.connections ?? []
            uploadTotal = snap.uploadTotal
            downloadTotal = snap.downloadTotal
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        toastDismissTask?.cancel()
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }

    // MARK: - Persistence

    private func loadPersistedState() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: StoragePaths.settingsFile),
           let loaded = try? decoder.decode(AppSettings.self, from: data) {
            settings = loaded
        }

        if let data = try? Data(contentsOf: StoragePaths.rulesFile),
           let loaded = try? decoder.decode([UserRule].self, from: data) {
            userRules = loaded
        } else {
            // Seed helpful default whitelist rules on first launch
            userRules = [
                UserRule(matchType: .ipCIDR, value: "192.168.0.0/16", target: "DIRECT", note: "局域网默认直连"),
                UserRule(matchType: .ipCIDR, value: "10.0.0.0/8", target: "DIRECT", note: "内网网段默认直连"),
                UserRule(matchType: .domainSuffix, value: "local", target: "DIRECT", note: "本地域名直连")
            ]
            persistRules()
        }

        if let data = try? Data(contentsOf: StoragePaths.profilesIndexFile),
           let doc = try? decoder.decode(ProfilesIndexDocument.self, from: data) {
            profiles = doc.profiles
            activeProfileID = doc.activeProfileID
        }
    }

    private func persistSettings() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(settings) {
            try? data.write(to: StoragePaths.settingsFile, options: .atomic)
        }
    }

    private func persistRules() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(userRules) {
            try? data.write(to: StoragePaths.rulesFile, options: .atomic)
        }
    }

    private func persistProfiles() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        let doc = ProfilesIndexDocument(activeProfileID: activeProfileID, profiles: profiles)
        if let data = try? encoder.encode(doc) {
            try? data.write(to: StoragePaths.profilesIndexFile, options: .atomic)
        }
    }
}
