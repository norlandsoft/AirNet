import SwiftUI
import AirNetCore

enum SidebarItem: String, CaseIterable, Identifiable {
    case dashboard = "概览"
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
        case .whitelist: return "checkmark.shield"
        case .rules: return "arrow.triangle.branch"
        case .proxies: return "server.rack"
        case .connections: return "waveform.path.ecg"
        case .profiles: return "doc.text"
        case .settings: return "gearshape"
        }
    }
}

struct MainWindowView: View {
    @Bindable var store: AirNetStore
    @State private var selection: SidebarItem = .whitelist

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $selection) { item in
                HStack {
                    Label(item.rawValue, systemImage: item.icon)
                    Spacer()
                    if let badge = badgeText(for: item) {
                        Text(badge)
                            .font(.caption2.monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(item)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 250)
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
                                .foregroundStyle(.yellow)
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
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(Color.orange.opacity(0.4), lineWidth: 1)
                        )
                        .shadow(radius: 6, y: 2)
                    }

                    if let toast = store.toastMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text(toast)
                                .font(.callout.weight(.medium))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.ultraThickMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
                        .shadow(radius: 6, y: 2)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(16)
                .animation(.easeInOut(duration: 0.2), value: store.toastMessage)
                .animation(.easeInOut(duration: 0.2), value: store.lastError)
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

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            HStack(spacing: 8) {
                Circle()
                    .fill(store.isCoreRunning ? Color.green : Color.red.opacity(0.75))
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.isCoreRunning ? "内核运行中" : "内核未运行")
                        .font(.caption.weight(.semibold))
                    Text(store.settings.tunEnabled ? "TUN 全局接管" : (store.settings.systemProxyEnabled ? "系统代理已开启" : "仅监听本地端口"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            if store.isCoreRunning {
                HStack(spacing: 10) {
                    Label(Formatters.speed(store.currentTraffic.down), systemImage: "arrow.down")
                        .foregroundStyle(.blue)
                    Spacer()
                    Label(Formatters.speed(store.currentTraffic.up), systemImage: "arrow.up")
                        .foregroundStyle(.green)
                }
                .font(.caption2.monospacedDigit())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}
