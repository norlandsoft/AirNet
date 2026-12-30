import SwiftUI
import AirNetCore

struct DashboardView: View {
    @Bindable var store: AirNetStore
    let onNavigate: (SidebarItem) -> Void

    @State private var quickDomainInput: String = ""
    @State private var quickCategory: RuleCategory = .whitelist

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerRow

                activeNodeHeroCard

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)],
                    spacing: 14
                ) {
                    systemProxyCard
                    tunModeCard
                }

                proxyModeCard

                trafficTelemetryCard

                quickRuleCard
            }
            .padding(24)
        }
        .background(AirNetCanvasBackground())
        .navigationTitle("概览")
    }

    // MARK: - Top Header

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 14) {
            AirNetBrandLogo(size: 50, showGlow: store.isCoreRunning)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    Text("AirNet")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    StatusPill(
                        isActive: store.isCoreRunning,
                        activeText: "mihomo \(store.coreVersion)",
                        inactiveText: "内核已停止"
                    )
                }
                Text(subtitleText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 8) {
                if store.isCoreRunning {
                    Button {
                        Task { await store.restartCore() }
                    } label: {
                        Label("重启", systemImage: "arrow.clockwise")
                    }
                    .controlSize(.regular)

                    Button {
                        Task { await store.stopCore() }
                    } label: {
                        Label("停止", systemImage: "stop.fill")
                    }
                    .controlSize(.regular)
                } else {
                    Button {
                        Task { await store.startCore() }
                    } label: {
                        Label("启动内核", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AirNetPalette.cyan)
                    .controlSize(.regular)
                }
            }
            .disabled(store.isBusy)
        }
    }

    private var subtitleText: String {
        if let active = store.activeProfile {
            return "当前订阅：\(active.name) · \(active.nodeCount) 个节点 · \(store.userRules.filter(\.isEnabled).count) 条个人规则生效中"
        }
        return "尚未导入机场订阅 · 当前内置极简内核配置，可随时添加白名单或导入订阅"
    }

    // MARK: - Hero Active Node Card

    private var activeNodeHeroCard: some View {
        let info = store.activeNodeInfo
        let accent: Color = {
            guard let info else { return AirNetPalette.cyan }
            if info.isReject { return AirNetPalette.rose }
            if info.isDirect { return AirNetPalette.emerald }
            return AirNetPalette.cyan
        }()

        return CardContainer(accent: accent, isHighlighted: store.isCoreRunning, padding: 20) {
            if let info {
                HStack(alignment: .center, spacing: 18) {
                    // Left icon orb
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [accent.opacity(0.28), accent.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 56, height: 56)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(accent.opacity(0.4), lineWidth: 1)
                            )
                        Image(systemName: info.isDirect ? "arrow.right.circle.fill" : "antenna.radiowaves.left.and.right")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(accent)
                    }

                    // Middle: Chain + Big Node Name + Badges
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Text("当前连接节点")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            if info.chain.count > 1 {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                ForEach(Array(info.chain.dropLast().enumerated()), id: \.offset) { idx, hop in
                                    if idx > 0 {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    Text(hop)
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }

                        HStack(alignment: .center, spacing: 10) {
                            PulsingStatusDot(color: accent, isPulsing: true, size: 8)
                            Text(info.resolvedNodeName)
                                .font(.system(size: 21, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .textSelection(.enabled)
                        }

                        HStack(spacing: 8) {
                            Text(info.nodeType)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(accent.opacity(0.14), in: Capsule())
                                .foregroundStyle(accent)

                            if !info.isDirect && !info.isReject {
                                LatencyPill(
                                    delay: info.delay,
                                    isTesting: store.testingNodeNames.contains(info.resolvedNodeName)
                                )
                            }

                            Text(store.settings.proxyMode.displayName)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    // Right actions: Quick Test + Quick Switch Menu + All Nodes
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 8) {
                            if !info.isDirect && !info.isReject {
                                Button {
                                    Task { await store.testNodeDelay(name: info.resolvedNodeName) }
                                } label: {
                                    Label("测延迟", systemImage: "bolt.horizontal.fill")
                                }
                                .controlSize(.small)
                                .disabled(store.testingNodeNames.contains(info.resolvedNodeName))
                            }

                            if let groupName = info.primaryGroup, info.isGroupSelectable, !info.selectableNodes.isEmpty {
                                Menu {
                                    ForEach(info.selectableNodes.prefix(30), id: \.self) { candidate in
                                        Button {
                                            Task { await store.selectNode(group: groupName, node: candidate) }
                                        } label: {
                                            HStack {
                                                Text(candidate)
                                                if info.selectedInGroup == candidate {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                    if info.selectableNodes.count > 30 {
                                        Divider()
                                        Button("在节点页查看全部 \(info.selectableNodes.count) 个节点…") {
                                            onNavigate(.proxies)
                                        }
                                    }
                                } label: {
                                    Label("快速切换", systemImage: "arrow.left.arrow.right")
                                }
                                .controlSize(.small)
                                .menuStyle(.borderedButton)
                                .fixedSize()
                            }
                        }

                        Button {
                            onNavigate(store.profiles.isEmpty ? .profiles : .proxies)
                        } label: {
                            Text(store.profiles.isEmpty ? "导入机场订阅 →" : "全部节点与测速 →")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.link)
                    }
                }
            } else {
                // Core stopped or no nodes loaded yet
                HStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.secondary.opacity(0.12))
                            .frame(width: 52, height: 52)
                        Image(systemName: "network.slash")
                            .font(.system(size: 22))
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("当前连接节点")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(store.isCoreRunning ? "暂未检测到可用代理节点" : "内核未启动，尚未建立连接")
                            .font(.headline)
                        Text(store.isCoreRunning ? "请在「订阅配置」导入机场订阅或本地 YAML" : "点击右上角「启动内核」开始接管与分流")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !store.isCoreRunning {
                        Button("立即启动") {
                            Task { await store.startCore() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AirNetPalette.cyan)
                    } else {
                        Button("导入订阅") {
                            onNavigate(.profiles)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AirNetPalette.cyan)
                    }
                }
            }
        }
    }

    // MARK: - System Proxy & TUN Cards

    private var systemProxyCard: some View {
        let on = store.settings.systemProxyEnabled
        return CardContainer(accent: AirNetPalette.cyan, isHighlighted: on) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((on ? AirNetPalette.cyan : Color.secondary).opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: "globe")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(on ? AirNetPalette.cyan : .secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("macOS 系统代理")
                        .font(.headline)
                    Text("HTTP & SOCKS5 · 127.0.0.1:\(String(store.settings.mixedPort))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(on ? "已接管浏览器与系统网络请求" : "点击右侧开关一键接管系统代理")
                        .font(.caption2)
                        .foregroundStyle(on ? AirNetPalette.cyan : .secondary)
                }

                Spacer()

                Toggle("", isOn: Binding(
                    get: { store.settings.systemProxyEnabled },
                    set: { enabled in Task { await store.setSystemProxy(enabled: enabled) } }
                ))
                .toggleStyle(.switch)
                .tint(AirNetPalette.cyan)
                .labelsHidden()
            }
        }
    }

    private var tunModeCard: some View {
        let on = store.settings.tunEnabled
        return CardContainer(accent: AirNetPalette.emerald, isHighlighted: on) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill((on ? AirNetPalette.emerald : Color.secondary).opacity(0.15))
                            .frame(width: 38, height: 38)
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(on ? AirNetPalette.emerald : .secondary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("TUN 虚拟网卡模式")
                            .font(.headline)
                        Text(store.isHelperInstalled
                             ? "特权守护 v\(store.helperVersion ?? "1.0") · 协议栈 \(store.settings.tunStack.rawValue)"
                             : "接管终端、CLI 与全系统 TCP/UDP 流量")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(on ? "utun 虚拟网卡运行中，已自动接管路由与 DNS" : (store.isHelperInstalled ? "已授权，随时可免密开启" : "需安装一次特权服务即可免密使用"))
                            .font(.caption2)
                            .foregroundStyle(on ? AirNetPalette.emerald : .secondary)
                    }

                    Spacer()

                    Toggle("", isOn: Binding(
                        get: { store.settings.tunEnabled },
                        set: { enabled in Task { await store.setTunMode(enabled: enabled) } }
                    ))
                    .toggleStyle(.switch)
                    .tint(AirNetPalette.emerald)
                    .labelsHidden()
                    .disabled(!store.isHelperInstalled && !store.settings.tunEnabled)
                }

                if !store.isHelperInstalled {
                    HStack(spacing: 10) {
                        Button("一键安装 TUN 特权服务") {
                            Task { await store.installPrivilegedHelper() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AirNetPalette.emerald)
                        .controlSize(.small)
                        .disabled(store.isBusy)

                        Text("仅需授权一次，之后免密切换")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Proxy Mode Selector

    private var proxyModeCard: some View {
        CardContainer {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("分流模式")
                        .font(.headline)
                    Text("规则分流下，你的白名单与自定义规则始终最高优先级匹配")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(ProxyMode.allCases) { mode in
                        let selected = store.settings.proxyMode == mode
                        Button {
                            Task { await store.setProxyMode(mode) }
                        } label: {
                            Label(mode.displayName, systemImage: mode.symbolName)
                                .font(.callout.weight(selected ? .semibold : .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    selected
                                        ? AnyShapeStyle(AirNetPalette.brandGradient)
                                        : AnyShapeStyle(Color.primary.opacity(0.06)),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Live Traffic Telemetry Card

    private var trafficTelemetryCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("实时网络遥测", systemImage: "waveform.path.ecg")
                        .font(.headline)
                    Spacer()
                    Button("从实时连接一键加白名单 →") {
                        onNavigate(.connections)
                    }
                    .buttonStyle(.link)
                    .font(.caption.weight(.medium))
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4),
                    spacing: 10
                ) {
                    telemetryMetricTile(
                        title: "下载速率",
                        value: Formatters.speed(store.currentTraffic.down),
                        icon: "arrow.down.circle.fill",
                        color: AirNetPalette.sky
                    )
                    telemetryMetricTile(
                        title: "上传速率",
                        value: Formatters.speed(store.currentTraffic.up),
                        icon: "arrow.up.circle.fill",
                        color: AirNetPalette.emerald
                    )
                    telemetryMetricTile(
                        title: "活跃连接",
                        value: "\(store.connections.count)",
                        icon: "link.circle.fill",
                        color: AirNetPalette.indigo
                    )
                    telemetryMetricTile(
                        title: "本次累计",
                        value: Formatters.bytes(store.downloadTotal + store.uploadTotal),
                        icon: "chart.bar.fill",
                        color: AirNetPalette.amber
                    )
                }

                TrafficSparkline(samples: store.trafficHistory)
                    .frame(height: 86)
                    .padding(.top, 2)
            }
        }
    }

    private func telemetryMetricTile(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(.title3, design: .rounded).monospacedDigit().weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.75)
        )
    }

    // MARK: - Quick Whitelist Command Bar

    private var quickRuleCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("极速添加白名单 / 强制代理", systemImage: "bolt.shield.fill")
                        .font(.headline)
                        .foregroundStyle(AirNetPalette.emerald)
                    Spacer()
                    Button("管理全部白名单 →") {
                        onNavigate(.whitelist)
                    }
                    .buttonStyle(.link)
                    .font(.caption.weight(.medium))
                }

                HStack(spacing: 10) {
                    Picker("", selection: $quickCategory) {
                        ForEach(RuleCategory.allCases) { cat in
                            Text(cat.displayName).tag(cat)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 120)

                    TextField("粘贴任意网址、域名、IP 或应用名（如 https://www.baidu.com 或 curl）", text: $quickDomainInput)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { submitQuickRule() }

                    Button("添加并生效") {
                        submitQuickRule()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AirNetPalette.cyan)
                    .disabled(quickDomainInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let parsed = RuleInputParser.parse(quickDomainInput, preferRootDomain: true) {
                    HStack(spacing: 6) {
                        Text("智能识别：")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        MatchTypeTag(rawType: parsed.matchType.rawValue)
                        Text(parsed.value)
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                        Image(systemName: "arrow.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TargetBadge(target: quickCategory == .proxy ? store.resolvedDefaultProxyTarget : quickCategory.defaultTarget)
                    }
                }
            }
        }
    }

    private func submitQuickRule() {
        let raw = quickDomainInput
        quickDomainInput = ""
        Task {
            await store.quickAddRule(
                input: raw,
                category: quickCategory,
                preferRootDomain: true
            )
        }
    }
}
