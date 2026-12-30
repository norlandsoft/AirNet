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
                    VStack(alignment: .leading, spacing: 3) {
                        Text("实时连接监控")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                        Text("发现网站或应用走错线路？点击右侧「直连 / 代理 / 屏蔽」，自动写规则并立刻重连")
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
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))

                    Toggle("一键加规则时提取主域名", isOn: $useRootDomainOnQuickAdd)
                        .font(.caption)

                    Text("\(filteredConnections.count) 个连接")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(AirNetPalette.cyan.opacity(0.14), in: Capsule())
                        .foregroundStyle(AirNetPalette.cyan)
                }
            }
            .padding(22)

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
                            .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .background(AirNetCanvasBackground())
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

            HStack(spacing: 5) {
                quickActionPill("直连", color: AirNetPalette.emerald) {
                    Task { await store.addRuleFromConnection(conn, category: .whitelist, useRootDomain: useRootDomainOnQuickAdd) }
                }
                .help("加入直连白名单并断开旧连接重连")

                quickActionPill("代理", color: AirNetPalette.cyan) {
                    Task { await store.addRuleFromConnection(conn, category: .proxy, useRootDomain: useRootDomainOnQuickAdd) }
                }
                .help("加入强制代理并断开旧连接重连")

                quickActionPill("屏蔽", color: AirNetPalette.rose) {
                    Task { await store.addRuleFromConnection(conn, category: .blocklist, useRootDomain: useRootDomainOnQuickAdd) }
                }
                .help("加入屏蔽黑名单并断开连接")

                Button {
                    Task { await store.closeConnection(id: conn.id) }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("仅断开此连接")
            }
        }
        .padding(.vertical, 5)
    }

    private func quickActionPill(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(color.opacity(0.32), lineWidth: 0.75)
                )
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }
}
