import SwiftUI
import AppKit
import AirNetCore

struct MenuBarView: View {
    @Bindable var store: AirNetStore
    let onOpenMainWindow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Branded Header
            HStack(spacing: 10) {
                AirNetBrandLogo(size: 32, showGlow: store.isCoreRunning)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AirNet")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                    Text(store.isCoreRunning ? "运行中 · \(store.coreVersion)" : "内核已停止")
                        .font(.caption2)
                        .foregroundStyle(store.isCoreRunning ? AirNetPalette.emerald : .secondary)
                }
                Spacer()
                if store.isCoreRunning {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("↓ \(Formatters.speed(store.currentTraffic.down))")
                            .foregroundStyle(AirNetPalette.sky)
                        Text("↑ \(Formatters.speed(store.currentTraffic.up))")
                            .foregroundStyle(AirNetPalette.emerald)
                    }
                    .font(.caption2.monospacedDigit().weight(.medium))
                }
            }

            // Current Active Node Strip
            if let activeNode = store.activeNodeInfo {
                HStack(spacing: 8) {
                    PulsingStatusDot(
                        color: activeNode.isDirect ? AirNetPalette.emerald : AirNetPalette.cyan,
                        isPulsing: true,
                        size: 6
                    )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("当前节点")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(activeNode.resolvedNodeName)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    Spacer()
                    if let delay = activeNode.delay {
                        Text("\(delay) ms")
                            .font(.caption2.monospacedDigit().weight(.bold))
                            .foregroundStyle(AirNetPalette.delayColor(delay))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AirNetPalette.cyan.opacity(0.10), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(AirNetPalette.cyan.opacity(0.28), lineWidth: 0.75)
                )
            }

            // Side-by-side quick toggles
            HStack(spacing: 8) {
                quickToggleTile(
                    title: "系统代理",
                    subtitle: ":\(String(store.settings.mixedPort))",
                    icon: "globe",
                    isOn: store.settings.systemProxyEnabled,
                    accent: AirNetPalette.cyan
                ) {
                    Task { await store.setSystemProxy(enabled: !store.settings.systemProxyEnabled) }
                }

                quickToggleTile(
                    title: "TUN 模式",
                    subtitle: store.isHelperInstalled ? store.settings.tunStack.rawValue : "需安装服务",
                    icon: "shield.lefthalf.filled",
                    isOn: store.settings.tunEnabled,
                    accent: AirNetPalette.emerald,
                    disabled: !store.isHelperInstalled && !store.settings.tunEnabled
                ) {
                    Task { await store.setTunMode(enabled: !store.settings.tunEnabled) }
                }
            }

            // Mode switcher
            HStack(spacing: 4) {
                ForEach(ProxyMode.allCases) { mode in
                    let selected = store.settings.proxyMode == mode
                    Button {
                        Task { await store.setProxyMode(mode) }
                    } label: {
                        Text(mode.displayName)
                            .font(.caption.weight(selected ? .semibold : .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                selected ? AnyShapeStyle(AirNetPalette.brandGradient) : AnyShapeStyle(Color.primary.opacity(0.06)),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .foregroundStyle(selected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Clipboard quick-add whitelist
            Button {
                addClipboardToWhitelist()
            } label: {
                Label("将剪贴板网址/域名加入直连白名单", systemImage: "checkmark.shield.fill")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 2)
            }
            .buttonStyle(.bordered)
            .tint(AirNetPalette.emerald)

            // Primary proxy group quick selector
            if let primaryGroup = store.selectableProxyGroups.first, let nodes = primaryGroup.all, !nodes.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(primaryGroup.name) · 快速切换")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(nodes.prefix(12), id: \.self) { node in
                                let isSelected = primaryGroup.now == node
                                Button {
                                    Task { await store.selectNode(group: primaryGroup.name, node: node) }
                                } label: {
                                    HStack {
                                        Text(node)
                                            .font(.caption.weight(isSelected ? .semibold : .regular))
                                            .lineLimit(1)
                                        Spacer()
                                        if let delay = store.proxies[node]?.latestDelay {
                                            Text("\(delay)ms")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(AirNetPalette.delayColor(delay))
                                        }
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.caption2)
                                                .foregroundStyle(AirNetPalette.sky)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        isSelected ? AirNetPalette.cyan.opacity(0.14) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 145)
                }
            }

            Divider()

            HStack {
                Button("打开主界面") {
                    onOpenMainWindow()
                }
                .buttonStyle(.borderedProminent)
                .tint(AirNetPalette.cyan)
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
        .frame(width: 316)
    }

    private func quickToggleTile(
        title: String,
        subtitle: String,
        icon: String,
        isOn: Bool,
        accent: Color,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(isOn ? .white : .secondary)
                    .frame(width: 26, height: 26)
                    .background(isOn ? accent : Color.primary.opacity(0.08), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.caption.weight(.semibold))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(
                isOn ? accent.opacity(0.15) : Color.primary.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isOn ? accent.opacity(0.55) : Color.primary.opacity(0.08), lineWidth: 0.9)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1.0)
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
