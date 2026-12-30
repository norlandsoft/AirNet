import SwiftUI
import AirNetCore

enum SidebarItem: String, CaseIterable, Identifiable {
    case dashboard = "首页概览"
    case whitelist = "白名单管理"
    case rules = "规则分流"
    case proxies = "节点选择"
    case connections = "实时连接"
    case profiles = "订阅配置"
    case settings = "偏好设置"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "gauge.with.dots.needle.33percent"
        case .whitelist: return "checkmark.shield.fill"
        case .rules: return "arrow.triangle.branch"
        case .proxies: return "antenna.radiowaves.left.and.right"
        case .connections: return "waveform.path.ecg"
        case .profiles: return "doc.text.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct MainWindowView: View {
    @Bindable var store: AirNetStore
    @State private var selection: SidebarItem = .dashboard

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $selection) { item in
                HStack(spacing: 8) {
                    Label(item.rawValue, systemImage: item.icon)
                        .font(.body.weight(selection == item ? .semibold : .regular))
                    Spacer()
                    if let badge = badgeText(for: item) {
                        Text(badge)
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(
                                (selection == item ? AirNetPalette.cyan.opacity(0.24) : Color.primary.opacity(0.08)),
                                in: Capsule()
                            )
                            .foregroundStyle(selection == item ? AirNetPalette.sky : .secondary)
                    }
                }
                .padding(.vertical, 2)
                .tag(item)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 205, ideal: 222, max: 260)
            .safeAreaInset(edge: .top) {
                sidebarHeader
            }
            .safeAreaInset(edge: .bottom) {
                sidebarFooter
            }
        } detail: {
            ZStack(alignment: .bottom) {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(spacing: 8) {
                    if let error = store.lastError {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(AirNetPalette.amber)
                            Text(error)
                                .font(.callout)
                                .lineLimit(3)
                            Spacer()
                            Button {
                                store.lastError = nil
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(AirNetPalette.amber.opacity(0.5), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                    }

                    if let toast = store.toastMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(AirNetPalette.emerald)
                            Text(toast)
                                .font(.callout.weight(.medium))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(.ultraThickMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(AirNetPalette.emerald.opacity(0.35), lineWidth: 1))
                        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(18)
                .animation(.spring(duration: 0.25), value: store.toastMessage)
                .animation(.spring(duration: 0.25), value: store.lastError)
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selection {
        case .dashboard:
            DashboardView(store: store, onNavigate: { selection = $0 })
        case .whitelist:
            WhitelistView(store: store)
        case .rules:
            RulesView(store: store)
        case .proxies:
            ProxiesView(store: store)
        case .connections:
            ConnectionsView(store: store)
        case .profiles:
            ProfilesView(store: store)
        case .settings:
            SettingsView(store: store)
        }
    }

    private func badgeText(for item: SidebarItem) -> String? {
        switch item {
        case .whitelist:
            let count = store.userRules.filter { $0.category == .whitelist && $0.isEnabled }.count
            return count > 0 ? "\(count)" : nil
        case .rules:
            return "\(store.userRules.count)"
        case .connections:
            return store.connections.isEmpty ? nil : "\(store.connections.count)"
        default:
            return nil
        }
    }

    private var sidebarHeader: some View {
        HStack(spacing: 10) {
            AirNetBrandLogo(size: 32, showGlow: store.isCoreRunning)
            VStack(alignment: .leading, spacing: 1) {
                Text("AirNet")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                Text(store.settings.proxyMode.displayName)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(AirNetPalette.cyan)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    PulsingStatusDot(
                        color: store.isCoreRunning ? AirNetPalette.emerald : AirNetPalette.rose,
                        isPulsing: store.isCoreRunning,
                        size: 7
                    )
                    Text(store.isCoreRunning ? "内核运行中" : "内核已停止")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Text(store.settings.tunEnabled ? "TUN" : (store.settings.systemProxyEnabled ? "系统代理" : "本地"))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (store.settings.tunEnabled ? AirNetPalette.emerald : AirNetPalette.cyan).opacity(0.16),
                            in: Capsule()
                        )
                        .foregroundStyle(store.settings.tunEnabled ? AirNetPalette.emerald : AirNetPalette.cyan)
                }

                if let activeNode = store.activeNodeInfo {
                    HStack(spacing: 5) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(.caption2)
                            .foregroundStyle(AirNetPalette.sky)
                        Text(activeNode.resolvedNodeName)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                            .foregroundStyle(.primary)
                    }
                }

                if store.isCoreRunning {
                    HStack(spacing: 8) {
                        Label(Formatters.speed(store.currentTraffic.down), systemImage: "arrow.down")
                            .foregroundStyle(AirNetPalette.sky)
                        Spacer()
                        Label(Formatters.speed(store.currentTraffic.up), systemImage: "arrow.up")
                            .foregroundStyle(AirNetPalette.emerald)
                    }
                    .font(.caption2.monospacedDigit().weight(.medium))
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
    }
}
