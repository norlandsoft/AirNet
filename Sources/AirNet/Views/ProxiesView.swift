import SwiftUI
import AirNetCore

struct ProxiesView: View {
    @Bindable var store: AirNetStore
    @State private var searchText: String = ""
    @State private var expandedGroups: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("节点与策略组")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("点击节点卡片立即切换出口；点击策略组右侧「测速」批量检测延迟")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("搜索节点…", text: $searchText)
                        .textFieldStyle(.plain)
                        .frame(width: 190)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))

                Button {
                    Task { await store.refreshProxies() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新节点列表")
            }
            .padding(22)

            Divider()

            if !store.isCoreRunning {
                ContentUnavailableView {
                    Label("内核未启动", systemImage: "antenna.radiowaves.left.and.right")
                } description: {
                    Text("请先在首页启动 mihomo 内核以查看并切换代理节点。")
                } actions: {
                    Button("立即启动内核") {
                        Task { await store.startCore() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AirNetPalette.cyan)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.selectableProxyGroups.isEmpty {
                ContentUnavailableView {
                    Label("暂无策略组", systemImage: "antenna.radiowaves.left.and.right")
                } description: {
                    Text("请先在「订阅配置」中导入机场订阅或本地 YAML 配置文件。")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(store.selectableProxyGroups) { group in
                            groupCard(group)
                        }
                    }
                    .padding(22)
                }
            }
        }
        .background(AirNetCanvasBackground())
        .onAppear {
            if expandedGroups.isEmpty, let first = store.selectableProxyGroups.first?.name {
                expandedGroups.insert(first)
            }
        }
    }

    private func groupCard(_ group: MihomoProxyNode) -> some View {
        let isExpanded = expandedGroups.contains(group.name) || !searchText.isEmpty
        let allNodes = group.all ?? []
        let filteredNodes = searchText.trimmingCharacters(in: .whitespaces).isEmpty
            ? allNodes
            : allNodes.filter { $0.localizedCaseInsensitiveContains(searchText) }

        return CardContainer {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            if expandedGroups.contains(group.name) {
                                expandedGroups.remove(group.name)
                            } else {
                                expandedGroups.insert(group.name)
                            }
                        }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.caption.bold())
                                .foregroundStyle(.secondary)
                            Text(group.name)
                                .font(.headline)
                            Text(group.type)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                                .foregroundStyle(.secondary)
                            if let now = group.now {
                                TargetBadge(target: now)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text("\(filteredNodes.count) 个节点")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Button {
                        Task { await store.testGroupDelays(group: group.name) }
                    } label: {
                        Label("测速", systemImage: "bolt.horizontal.fill")
                    }
                    .controlSize(.small)
                }

                if isExpanded {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], spacing: 10) {
                        ForEach(filteredNodes, id: \.self) { nodeName in
                            nodeTile(group: group, nodeName: nodeName)
                        }
                    }
                }
            }
        }
    }

    private func nodeTile(group: MihomoProxyNode, nodeName: String) -> some View {
        let isSelected = group.now == nodeName
        let detail = store.proxies[nodeName]
        let isTesting = store.testingNodeNames.contains(nodeName)

        return Button {
            if group.isSelectable {
                Task { await store.selectNode(group: group.name, node: nodeName) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if isSelected {
                        PulsingStatusDot(color: AirNetPalette.sky, isPulsing: true, size: 6)
                    }
                    Text(nodeName)
                        .font(.callout.weight(isSelected ? .semibold : .medium))
                        .lineLimit(1)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(AirNetPalette.sky)
                            .font(.caption)
                    }
                }

                HStack {
                    Text(detail?.type ?? "")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if isTesting {
                        ProgressView()
                            .controlSize(.mini)
                    } else if let delay = detail?.latestDelay {
                        Text("\(delay) ms")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(AirNetPalette.delayColor(delay))
                    } else if nodeName != "DIRECT" && nodeName != "REJECT" {
                        Button("测速") {
                            Task { await store.testNodeDelay(name: nodeName) }
                        }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected
                    ? AnyShapeStyle(LinearGradient(colors: [AirNetPalette.cyan.opacity(0.20), AirNetPalette.indigo.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    : AnyShapeStyle(Color.primary.opacity(0.045)),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isSelected ? AirNetPalette.sky.opacity(0.75) : Color.primary.opacity(0.08),
                        lineWidth: isSelected ? 1.4 : 0.8
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
