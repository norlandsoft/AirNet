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

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                    systemProxyCard
                    tunModeCard
                }

                proxyModeCard

                quickRuleCard

                trafficCard
            }
            .padding(24)
        }
        .navigationTitle("概览")
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 14) {
            AirNetBrandLogo(size: 46)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 10) {
                    Text("AirNet")
                        .font(.title.bold())
                    StatusPill(
                        isActive: store.isCoreRunning,
                        activeText: "mihomo \(store.coreVersion)",
                        inactiveText: "内核已停止"
                    )
                }
                Text(store.activeProfile.map { "当前订阅：\($0.name)（\($0.nodeCount) 个节点，\($0.ruleCount) 条订阅规则 + \(store.userRules.count) 条我的规则）" }
                     ?? "尚未导入机场订阅（当前使用内置极简配置，仍可随时管理白名单与规则）")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                if store.isCoreRunning {
                    Button("重启内核") {
                        Task { await store.restartCore() }
                    }
                    Button("停止") {
                        Task { await store.stopCore() }
                    }
                } else {
                    Button("启动内核") {
                        Task { await store.startCore() }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .disabled(store.isBusy)
        }
    }

    private var systemProxyCard: some View {
        CardContainer {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("macOS 系统代理", systemImage: "globe")
                        .font(.headline)
                    Text("自动配置 Wi-Fi / 以太网 HTTP & SOCKS 代理（127.0.0.1:\(String(store.settings.mixedPort))）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { store.settings.systemProxyEnabled },
                    set: { enabled in Task { await store.setSystemProxy(enabled: enabled) } }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
            }
        }
    }

    private var tunModeCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("TUN 虚拟网卡模式", systemImage: "shield.lefthalf.filled")
                            .font(.headline)
                        Text(store.isHelperInstalled
                             ? "特权服务已就绪（v\(store.helperVersion ?? "1.0")），可接管终端与全系统 TCP/UDP 流量"
                             : "接管终端命令行及非代理感知应用，需先安装一次特权服务")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { store.settings.tunEnabled },
                        set: { enabled in Task { await store.setTunMode(enabled: enabled) } }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .disabled(!store.isHelperInstalled && !store.settings.tunEnabled)
                }

                if !store.isHelperInstalled {
                    HStack {
                        Button("一键安装 TUN 特权服务") {
                            Task { await store.installPrivilegedHelper() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(store.isBusy)

                        Text("仅需输入一次开机密码，之后免密开关 TUN")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var proxyModeCard: some View {
        CardContainer {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("分流模式")
                        .font(.headline)
                    Text("规则分流下，你的白名单与自定义规则始终最先匹配")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Picker("模式", selection: Binding(
                    get: { store.settings.proxyMode },
                    set: { mode in Task { await store.setProxyMode(mode) } }
                )) {
                    ForEach(ProxyMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.symbolName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 320)
            }
        }
    }

    private var quickRuleCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("快速加入白名单 / 强制代理", systemImage: "bolt.shield")
                        .font(.headline)
                    Spacer()
                    Button("管理全部白名单 →") {
                        onNavigate(.whitelist)
                    }
                    .buttonStyle(.link)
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
                    .disabled(quickDomainInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let parsed = RuleInputParser.parse(quickDomainInput, preferRootDomain: true) {
                    HStack(spacing: 6) {
                        Text("自动识别：")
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

    private var trafficCard: some View {
        CardContainer {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("实时流量与连接", systemImage: "waveform.path.ecg")
                        .font(.headline)
                    Spacer()
                    HStack(spacing: 16) {
                        Label("下载 \(Formatters.speed(store.currentTraffic.down))", systemImage: "arrow.down.circle.fill")
                            .foregroundStyle(.blue)
                        Label("上传 \(Formatters.speed(store.currentTraffic.up))", systemImage: "arrow.up.circle.fill")
                            .foregroundStyle(.green)
                    }
                    .font(.callout.monospacedDigit())
                }

                TrafficSparkline(samples: store.trafficHistory)
                    .frame(height: 68)

                HStack {
                    Text("活跃连接：\(store.connections.count)")
                    Text("·")
                    Text("累计下载：\(Formatters.bytes(store.downloadTotal))")
                    Text("·")
                    Text("累计上传：\(Formatters.bytes(store.uploadTotal))")
                    Spacer()
                    Button("从实时连接一键加白名单 →") {
                        onNavigate(.connections)
                    }
                    .buttonStyle(.link)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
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
