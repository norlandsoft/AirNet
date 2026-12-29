import SwiftUI
import AirNetCore

struct ConnectionsView: View {
    @Bindable var store: AirNetStore
    @State private var searchText: String = ""
    @State private var useRootDomainOnQuickAdd: Bool = true

    private var filteredConnections: [MihomoConnection] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = store.connections.sorted { ($0.download + $0.upload) > ($1.download + $1.upload) }
        if q.isEmpty { return list }
        return list.filter { conn in
            conn.metadata.effectiveHost.localizedCaseInsensitiveContains(q)
                || (conn.metadata.process ?? "").localizedCaseInsensitiveContains(q)
                || conn.chains.joined(separator: " ").localizedCaseInsensitiveContains(q)
                || conn.rule.localizedCaseInsensitiveContains(q)
                || conn.rulePayload.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("实时连接监控")
                            .font(.title2.bold())
                        Text("发现某个网站或应用走错线路？直接点击右侧「直连 / 代理 / 屏蔽」，自动写入白名单并立刻重连")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        Task { await store.closeAllConnections() }
                    } label: {
                        Label("全部断开", systemImage: "xmark.circle")
                    }
                    .disabled(store.connections.isEmpty)
                }

                HStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("按域名、进程名、出口或命中规则过滤…", text: $searchText)
                            .textFieldStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.25)))

                    Toggle("一键加规则时提取主域名", isOn: $useRootDomainOnQuickAdd)
                        .font(.caption)

                    Text("\(filteredConnections.count) 个连接")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .background(.bar)

            Divider()

            if !store.isCoreRunning {
                ContentUnavailableView {
                    Label("内核未运行", systemImage: "waveform.path.ecg")
                } description: {
                    Text("启动内核后这里将实时展示所有经过 AirNet 的连接。")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredConnections.isEmpty {
                ContentUnavailableView {
                    Label("当前无活跃连接", systemImage: "waveform.path.ecg")
                } description: {
                    Text("打开浏览器或开启系统代理/TUN 模式后，流量连接会实时出现在这里。")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(filteredConnections) { conn in
                        connectionRow(conn)
                    }
                }
                .listStyle(.inset)
            }
        }
    }

    private func connectionRow(_ conn: MihomoConnection) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(conn.metadata.effectiveHost)
                        .font(.system(.body, design: .monospaced).weight(.medium))
                        .lineLimit(1)
                        .textSelection(.enabled)
                    if let port = conn.metadata.destinationPort, !port.isEmpty {
                        Text(":\(port)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    if let proc = conn.metadata.process, !proc.isEmpty {
                        Label(proc, systemImage: "app")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("规则: \(conn.rule)\(conn.rulePayload.isEmpty ? "" : "(\(conn.rulePayload))")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                TargetBadge(target: conn.finalOutbound)
                Text("↓\(Formatters.bytes(conn.download))  ↑\(Formatters.bytes(conn.upload))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            // One-click routing buttons
            HStack(spacing: 4) {
                Button("直连") {
                    Task { await store.addRuleFromConnection(conn, category: .whitelist, useRootDomain: useRootDomainOnQuickAdd) }
                }
                .controlSize(.small)
                .help("加入直连白名单并断开旧连接重连")

                Button("代理") {
                    Task { await store.addRuleFromConnection(conn, category: .proxy, useRootDomain: useRootDomainOnQuickAdd) }
                }
                .controlSize(.small)
                .help("加入强制代理并断开旧连接重连")

                Button("屏蔽") {
                    Task { await store.addRuleFromConnection(conn, category: .blocklist, useRootDomain: useRootDomainOnQuickAdd) }
                }
                .controlSize(.small)
                .help("加入屏蔽黑名单并断开连接")

                Button {
                    Task { await store.closeConnection(id: conn.id) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("仅断开此连接")
            }
        }
        .padding(.vertical, 4)
    }
}
