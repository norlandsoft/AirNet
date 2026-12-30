import SwiftUI
import AppKit
import AirNetCore

struct ProfilesView: View {
    @Bindable var store: AirNetStore

    @State private var showAddRemoteSheet = false
    @State private var remoteName = ""
    @State private var remoteURL = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("订阅与配置管理")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("支持机场 Clash/Mihomo 订阅与本地 YAML 导入；更新订阅绝不覆盖你的个人白名单与规则")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    pickLocalYAML()
                } label: {
                    Label("导入本地 YAML", systemImage: "folder")
                }
                Button {
                    remoteName = ""
                    remoteURL = ""
                    showAddRemoteSheet = true
                } label: {
                    Label("添加订阅链接", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(AirNetPalette.cyan)
            }
            .padding(22)

            Divider()

            if store.profiles.isEmpty {
                ContentUnavailableView {
                    Label("尚未添加订阅配置", systemImage: "doc.text")
                } description: {
                    Text("添加机场 Clash/Mihomo 订阅链接，或直接导入你现有的本地 .yaml 配置文件。")
                } actions: {
                    HStack {
                        Button("添加订阅链接") {
                            showAddRemoteSheet = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AirNetPalette.cyan)

                        Button("导入本地 YAML") {
                            pickLocalYAML()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(store.profiles) { profile in
                            profileCard(profile)
                        }
                    }
                    .padding(22)
                }
            }
        }
        .background(AirNetCanvasBackground())
        .sheet(isPresented: $showAddRemoteSheet) {
            addRemoteSheet
        }
    }

    private func profileCard(_ profile: ProfileItem) -> some View {
        let isActive = store.activeProfileID == profile.id

        return CardContainer(accent: AirNetPalette.cyan, isHighlighted: isActive) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    Button {
                        Task { await store.selectProfile(id: profile.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                .font(.title2)
                                .foregroundStyle(isActive ? AirNetPalette.cyan : .secondary)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(profile.name)
                                        .font(.headline)
                                    Text(profile.sourceType == .remote ? "远程订阅" : "本地导入")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.07), in: Capsule())
                                    if isActive {
                                        Text("当前使用")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(AirNetPalette.cyan.opacity(0.16), in: Capsule())
                                            .foregroundStyle(AirNetPalette.cyan)
                                    }
                                }
                                Text("\(profile.nodeCount) 个节点 · \(profile.ruleCount) 条订阅规则 · 更新于 \(Formatters.relativeDate(profile.updatedAt))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    HStack(spacing: 8) {
                        if profile.sourceType == .remote {
                            Button {
                                Task { await store.refreshProfile(id: profile.id) }
                            } label: {
                                Label("更新", systemImage: "arrow.clockwise")
                            }
                            .controlSize(.small)
                            .disabled(store.isBusy)
                        }

                        Button {
                            let fileURL = StoragePaths.profileFileURL(fileName: profile.fileName)
                            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                        } label: {
                            Image(systemName: "folder")
                        }
                        .buttonStyle(.borderless)
                        .help("在 Finder 中显示原配置")

                        Button(role: .destructive) {
                            Task { await store.deleteProfile(id: profile.id) }
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("删除此订阅")
                    }
                }

                if let usage = profile.usage, usage.total > 0 {
                    VStack(alignment: .leading, spacing: 5) {
                        ProgressView(value: usage.progress)
                            .tint(usage.progress > 0.85 ? AirNetPalette.amber : AirNetPalette.cyan)
                        HStack {
                            Text("已用 \(Formatters.bytes(usage.used)) / 总计 \(Formatters.bytes(usage.total))")
                            Spacer()
                            if let expire = usage.expire {
                                Text("到期：\(expire.formatted(date: .abbreviated, time: .omitted))")
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var addRemoteSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("添加机场订阅链接")
                .font(.title3.bold())

            TextField("订阅名称（例如：主力机场）", text: $remoteName)
                .textFieldStyle(.roundedBorder)

            TextField("订阅链接（https://...）", text: $remoteURL)
                .textFieldStyle(.roundedBorder)

            Text("AirNet 会以 Clash 兼容格式拉取订阅，并自动保留你的所有个人白名单和分流规则。")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("取消") { showAddRemoteSheet = false }
                    .keyboardShortcut(.cancelAction)
                Button(store.isBusy ? "正在拉取…" : "拉取并启用") {
                    Task {
                        let ok = await store.addRemoteProfile(name: remoteName, url: remoteURL)
                        if ok { showAddRemoteSheet = false }
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(AirNetPalette.cyan)
                .keyboardShortcut(.defaultAction)
                .disabled(remoteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    private func pickLocalYAML() {
        let panel = NSOpenPanel()
        panel.title = "选择 Clash / Mihomo YAML 配置文件"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.yaml, .plainText]
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                _ = await store.importLocalProfile(name: "", fileURL: url)
            }
        }
    }
}
