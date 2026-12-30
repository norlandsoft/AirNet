import SwiftUI
import AppKit
import AirNetCore

struct SettingsView: View {
    @Bindable var store: AirNetStore
    @State private var bypassText: String = ""
    @State private var portInput: String = ""
    @State private var controllerPortInput: String = ""

    var body: some View {
        Form {
            Section("TUN 模式与特权服务（推荐）") {
                LabeledContent("特权守护服务") {
                    HStack(spacing: 10) {
                        StatusPill(
                            isActive: store.isHelperInstalled,
                            activeText: "已安装 (v\(store.helperVersion ?? "1.0"))",
                            inactiveText: "未安装"
                        )
                        if store.isHelperInstalled {
                            Button("卸载服务", role: .destructive) {
                                Task { await store.uninstallPrivilegedHelper() }
                            }
                            .controlSize(.small)
                        } else {
                            Button("一键安装特权服务") {
                                Task { await store.installPrivilegedHelper() }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }

                Toggle("启用 TUN 虚拟网卡模式", isOn: Binding(
                    get: { store.settings.tunEnabled },
                    set: { enabled in Task { await store.setTunMode(enabled: enabled) } }
                ))
                .disabled(!store.isHelperInstalled && !store.settings.tunEnabled)

                Picker("TUN 协议栈", selection: Binding(
                    get: { store.settings.tunStack },
                    set: { val in Task { await store.updateSettings({ $0.tunStack = val }, restartRequired: store.settings.tunEnabled) } }
                )) {
                    ForEach(TunStack.allCases) { stack in
                        Text(stack.displayName).tag(stack)
                    }
                }

                Toggle("自动接管系统路由（auto-route）", isOn: Binding(
                    get: { store.settings.tunAutoRoute },
                    set: { val in Task { await store.updateSettings({ $0.tunAutoRoute = val }, restartRequired: store.settings.tunEnabled) } }
                ))

                Toggle("开启 TUN 时自动接管 macOS DNS（关闭时自动还原）", isOn: Binding(
                    get: { store.settings.tunDnsTakeover },
                    set: { val in Task { await store.updateSettings({ $0.tunDnsTakeover = val }) } }
                ))
            }

            Section("网络与端口") {
                HStack {
                    TextField("混合代理端口（HTTP + SOCKS5）", text: $portInput)
                        .frame(width: 240)
                    Spacer()
                    Button("应用端口") {
                        if let p = Int(portInput), p > 1024, p < 65535 {
                            Task { await store.updateSettings({ $0.mixedPort = p }, restartRequired: true) }
                        }
                    }
                    .controlSize(.small)
                }

                HStack {
                    TextField("本地控制 API 端口", text: $controllerPortInput)
                        .frame(width: 240)
                    Spacer()
                    Button("应用") {
                        if let p = Int(controllerPortInput), p > 1024, p < 65535 {
                            Task { await store.updateSettings({ $0.controllerPort = p }, restartRequired: true) }
                        }
                    }
                    .controlSize(.small)
                }

                Toggle("允许局域网设备连接（allow-lan）", isOn: Binding(
                    get: { store.settings.allowLan },
                    set: { val in Task { await store.updateSettings({ $0.allowLan = val }) } }
                ))

                Toggle("启用 IPv6 代理支持", isOn: Binding(
                    get: { store.settings.ipv6 },
                    set: { val in Task { await store.updateSettings({ $0.ipv6 = val }) } }
                ))

                Picker("默认「强制代理」目标策略组", selection: Binding(
                    get: { store.settings.defaultProxyTarget },
                    set: { val in Task { await store.updateSettings({ $0.defaultProxyTarget = val }) } }
                )) {
                    ForEach(store.availableRuleTargets.filter { $0 != "DIRECT" && $0 != "REJECT" }, id: \.self) { t in
                        Text(t).tag(t)
                    }
                }
            }

            Section("系统代理与安全保护") {
                Toggle("启动 AirNet 时自动启动内核", isOn: Binding(
                    get: { store.settings.autoStartCore },
                    set: { val in Task { await store.updateSettings({ $0.autoStartCore = val }) } }
                ))

                Toggle("退出 AirNet 时自动关闭系统代理并还原 DNS（防止断网）", isOn: Binding(
                    get: { store.settings.restoreSystemProxyOnQuit },
                    set: { val in Task { await store.updateSettings({ $0.restoreSystemProxyOnQuit = val }) } }
                ))

                VStack(alignment: .leading, spacing: 6) {
                    Text("系统代理绕过地址（每行一个，直连不经系统代理）")
                        .font(.callout)
                    TextEditor(text: $bypassText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(height: 90)
                        .padding(4)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.25)))
                    HStack {
                        Button("保存绕过列表") {
                            let items = bypassText
                                .components(separatedBy: .newlines)
                                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                .filter { !$0.isEmpty }
                            Task {
                                await store.updateSettings({ $0.systemProxyBypassDomains = items })
                                if store.settings.systemProxyEnabled {
                                    await store.setSystemProxy(enabled: true)
                                }
                            }
                        }
                        .controlSize(.small)

                        Button("恢复默认") {
                            bypassText = AppSettings.defaultBypassDomains.joined(separator: "\n")
                        }
                        .controlSize(.small)
                    }
                }
            }

            Section("内核与本地数据") {
                LabeledContent("mihomo 内核路径") {
                    Text(store.coreBinaryPath ?? "未找到内核")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                HStack(spacing: 10) {
                    Button("打开数据目录") {
                        NSWorkspace.shared.open(StoragePaths.appSupportDir)
                    }
                    Button("查看合成后的 config.yaml") {
                        NSWorkspace.shared.activateFileViewerSelecting([StoragePaths.runtimeConfigFile])
                    }
                    Button("查看内核运行日志") {
                        NSWorkspace.shared.open(StoragePaths.mihomoLogFile)
                    }
                    Button("刷新环境状态") {
                        store.refreshEnvironmentStatus()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AirNetCanvasBackground())
        .navigationTitle("偏好设置")
        .onAppear {
            portInput = String(store.settings.mixedPort)
            controllerPortInput = String(store.settings.controllerPort)
            bypassText = store.settings.systemProxyBypassDomains.joined(separator: "\n")
            store.refreshEnvironmentStatus()
        }
    }
}
