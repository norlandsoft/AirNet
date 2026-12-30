import SwiftUI
import AirNetCore

struct WhitelistView: View {
    @Bindable var store: AirNetStore

    @State private var selectedCategory: RuleCategory = .whitelist
    @State private var quickInput: String = ""
    @State private var quickNote: String = ""
    @State private var preferRootDomain: Bool = true
    @State private var selectedProxyTarget: String = "PROXY"
    @State private var searchText: String = ""
    @State private var editingRule: UserRule?
    @State private var showBatchSheet: Bool = false

    private var filteredRules: [UserRule] {
        store.userRules.filter { rule in
            guard rule.category == selectedCategory else { return false }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if q.isEmpty { return true }
            return rule.value.localizedCaseInsensitiveContains(q)
                || rule.note.localizedCaseInsensitiveContains(q)
                || rule.target.localizedCaseInsensitiveContains(q)
                || rule.matchType.displayName.localizedCaseInsensitiveContains(q)
        }
    }

    private var currentTarget: String {
        switch selectedCategory {
        case .whitelist: return "DIRECT"
        case .blocklist: return "REJECT"
        case .proxy:
            return selectedProxyTarget == "PROXY" ? store.resolvedDefaultProxyTarget : selectedProxyTarget
        }
    }

    private func accentColor(for category: RuleCategory) -> Color {
        switch category {
        case .whitelist: return AirNetPalette.emerald
        case .proxy: return AirNetPalette.cyan
        case .blocklist: return AirNetPalette.rose
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("白名单与黑白名单")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                        Text("无需手写 YAML，输入网址/域名/IP/应用名即刻热重载，更新机场订阅绝不被覆盖")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showBatchSheet = true
                    } label: {
                        Label("批量导入", systemImage: "square.and.arrow.down")
                    }
                }

                // Modern category pills
                HStack(spacing: 8) {
                    ForEach(RuleCategory.allCases) { cat in
                        let count = store.userRules.filter { $0.category == cat }.count
                        let selected = selectedCategory == cat
                        let tint = accentColor(for: cat)
                        Button {
                            selectedCategory = cat
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(selected ? Color.white : tint)
                                    .frame(width: 7, height: 7)
                                Text(cat.displayName)
                                    .font(.callout.weight(.semibold))
                                Text("\(count)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        (selected ? Color.white.opacity(0.24) : Color.primary.opacity(0.08)),
                                        in: Capsule()
                                    )
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                selected ? tint : Color.primary.opacity(0.055),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? tint.opacity(0.9) : Color.primary.opacity(0.08), lineWidth: 0.75)
                            )
                            .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                quickAddPanel
            }
            .padding(22)

            Divider()

            // Search & stats toolbar
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜索当前清单中的域名、IP、应用或备注…", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("共 \(filteredRules.count) 条")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)

            Divider()

            if filteredRules.isEmpty {
                ContentUnavailableView {
                    Label("暂无\(selectedCategory.displayName)条目", systemImage: "checkmark.shield")
                } description: {
                    Text(selectedCategory.subtitle)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(filteredRules) { rule in
                        ruleRow(rule)
                            .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .background(AirNetCanvasBackground())
        .sheet(item: $editingRule) { rule in
            RuleEditorSheet(
                availableTargets: store.availableRuleTargets,
                existingRule: rule
            ) { updated in
                Task { await store.updateRule(updated) }
            }
        }
        .sheet(isPresented: $showBatchSheet) {
            BatchAddRulesSheet(
                availableTargets: store.availableRuleTargets,
                defaultTarget: currentTarget
            ) { text, target, rootDomain, note in
                Task {
                    _ = await store.quickAddBatch(text: text, target: target, preferRootDomain: rootDomain, note: note)
                }
            }
        }
        .onAppear {
            selectedProxyTarget = store.resolvedDefaultProxyTarget
        }
    }

    private var quickAddPanel: some View {
        let tint = accentColor(for: selectedCategory)
        return CardContainer(accent: tint, isHighlighted: true, padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    TextField(
                        "输入域名、粘贴完整网址、IP/网段 或 应用名（回车直接加入\(selectedCategory.displayName)）",
                        text: $quickInput
                    )
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addQuickItem() }

                    if selectedCategory == .proxy {
                        Picker("目标组", selection: $selectedProxyTarget) {
                            ForEach(store.availableRuleTargets.filter { $0 != "DIRECT" && $0 != "REJECT" }, id: \.self) { t in
                                Text(t).tag(t)
                            }
                        }
                        .frame(width: 150)
                    }

                    Button {
                        addQuickItem()
                    } label: {
                        Label("添加", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(tint)
                    .disabled(quickInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                HStack(spacing: 14) {
                    Toggle("自动提取主域名（粘贴子域名链接时匹配整个站点）", isOn: $preferRootDomain)
                        .font(.caption)

                    TextField("备注（可选，如：公司内网）", text: $quickNote)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                        .frame(width: 200)

                    Spacer()

                    if let parsed = RuleInputParser.parse(quickInput, preferRootDomain: preferRootDomain) {
                        HStack(spacing: 6) {
                            Text("预览:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            MatchTypeTag(rawType: parsed.matchType.rawValue)
                            Text(parsed.value)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                            Image(systemName: "arrow.right")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            TargetBadge(target: parsed.suggestedTarget ?? currentTarget)
                        }
                    }
                }
            }
        }
    }

    private func ruleRow(_ rule: UserRule) -> some View {
        HStack(spacing: 12) {
            Toggle("", isOn: Binding(
                get: { rule.isEnabled },
                set: { _ in Task { await store.toggleRule(id: rule.id) } }
            ))
            .toggleStyle(.switch)
            .tint(accentColor(for: rule.category))
            .controlSize(.small)
            .labelsHidden()

            MatchTypeTag(rawType: rule.matchType.rawValue)
                .frame(width: 96, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(rule.value)
                    .font(.system(.body, design: .monospaced).weight(.medium))
                    .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                    .strikethrough(!rule.isEnabled)
                if !rule.note.isEmpty {
                    Text(rule.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Menu {
                Button("设为直连白名单（DIRECT）") {
                    changeTarget(rule, to: "DIRECT")
                }
                Button("设为强制代理（\(store.resolvedDefaultProxyTarget)）") {
                    changeTarget(rule, to: store.resolvedDefaultProxyTarget)
                }
                Button("设为屏蔽（REJECT）") {
                    changeTarget(rule, to: "REJECT")
                }
                if store.proxyGroupNames.count > 1 {
                    Divider()
                    ForEach(store.proxyGroupNames, id: \.self) { group in
                        Button("指定策略组：\(group)") {
                            changeTarget(rule, to: group)
                        }
                    }
                }
            } label: {
                TargetBadge(target: rule.target)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                editingRule = rule
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help("编辑规则")

            Button(role: .destructive) {
                Task { await store.deleteRule(id: rule.id) }
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("删除规则")
        }
        .padding(.vertical, 5)
    }

    private func addQuickItem() {
        let input = quickInput
        let note = quickNote
        quickInput = ""
        quickNote = ""
        Task {
            await store.quickAddRule(
                input: input,
                category: selectedCategory,
                targetOverride: selectedCategory == .proxy ? currentTarget : nil,
                preferRootDomain: preferRootDomain,
                note: note
            )
        }
    }

    private func changeTarget(_ rule: UserRule, to newTarget: String) {
        var updated = rule
        updated.target = newTarget
        Task { await store.updateRule(updated) }
    }
}
