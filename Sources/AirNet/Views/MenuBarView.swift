import SwiftUI
import AppKit
import AirNetCore

struct MenuBarView: View {
    @Bindable var store: AirNetStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(spacing: 10) {
                AirNetBrandLogo(size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AirNet")
                        .font(.headline)
                    Text(store.isCoreRunning ? "运行中 · \(store.coreVersion)" : "内核已停止")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if store.isCoreRunning {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("↓ \(Formatters.speed(store.currentTraffic.down))")
                            .foregroundStyle(.blue)
                        Text("↑ \(Formatters.speed(store.currentTraffic.up))")
                            .foregroundStyle(.green)
                    }
                    .font(.caption2.monospacedDigit())
                }
            }

            Divider()

            // Quick switches
            VStack(spacing: 8) {
                Toggle("系统代理（127.0.0.1:\(String(store.settings.mixedPort))）", isOn: Binding(
                    get: { store.settings.systemProxyEnabled },
                    set: { enabled in Task { await store.setSystemProxy(enabled: enabled) } }
                ))
                .toggleStyle(.switch)

                Toggle("TUN 虚拟网卡模式", isOn: Binding(
                    get: { store.settings.tunEnabled },
                    set: { enabled in Task { await store.setTunMode(enabled: enabled) } }
                ))
                .toggleStyle(.switch)
                .disabled(!store.isHelperInstalled && !store.settings.tunEnabled)
            }

            // Mode picker
            Picker("分流模式", selection: Binding(
                get: { store.settings.proxyMode },
                set: { mode in Task { await store.setProxyMode(mode) } }
            )) {
                ForEach(ProxyMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Divider()

            // Clipboard quick-add whitelist!
            Button {
                addClipboardToWhitelist()
            } label: {
                Label("将剪贴板网址/域名加入直连白名单", systemImage: "checkmark.shield.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)

            // Primary proxy group quick selector
            if let primaryGroup = store.selectableProxyGroups.first, let nodes = primaryGroup.all, !nodes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(primaryGroup.name)（当前：\(primaryGroup.now ?? "-")）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(nodes.prefix(12), id: \.self) { node in
                                Button {
                                    Task { await store.selectNode(group: primaryGroup.name, node: node) }
                                } label: {
                                    HStack {
                                        Text(node)
                                            .font(.caption)
                                            .lineLimit(1)
                                        Spacer()
                                        if primaryGroup.now == node {
                                            Image(systemName: "checkmark")
                                                .font(.caption2)
                                                .foregroundStyle(.blue)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 150)
                }
                Divider()
            }

            // Window & Quit actions
            HStack {
                Button("打开主界面") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Spacer()

                Button("退出") {
                    store.cleanupOnQuit()
                    NSApp.terminate(nil)
                }
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 300)
    }

    private func addClipboardToWhitelist() {
        guard let str = NSPasteboard.general.string(forType: .string),
              !str.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            store.lastError = "剪贴板为空，请先复制一个网址或域名"
            return
        }
        Task {
            await store.quickAddRule(input: str, category: .whitelist, preferRootDomain: true, note: "菜单栏快捷添加")
        }
    }
}
