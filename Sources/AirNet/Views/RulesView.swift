import SwiftUI
import AirNetCore

private enum RulesTab: String, CaseIterable, Identifiable {
    case mine = "我的分流规则（优先执行）"
    case subscription = "订阅自带规则（只读参照）"
    var id: String { rawValue }
}

struct RulesView: View {
    @Bindable var store: AirNetStore

    @State private var selectedTab: RulesTab = .mine
    @State private var searchText: String = ""
    @State private var testQuery: String = ""
    @State private var showCreateSheet: Bool = false
    @State private var editingRule: UserRule?

    private var evaluation: RuleMatchEvaluation? {
        let q = testQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        return store.testRuleMatch(query: q)
    }

    private var filteredSubscriptionRules: [ParsedRule] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return store.subscriptionRules }
        return store.subscriptionRules.filter {
            $0.raw.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("可视化规则分流")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                        Text("规则按从上到下顺序匹配；拖拽「我的规则」即可直接调整优先级")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        showCreateSheet = true
                    } label: {
                        Label("新建分流规则", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AirNetPalette.cyan)
                }

                ruleTesterCard

                HStack {
                    Picker("", selection: $selectedTab) {
                        Text("我的分流规则 (\(store.userRules.count))").tag(RulesTab.mine)
                        Text("订阅自带规则 (\(store.subscriptionRules.count))").tag(RulesTab.subscription)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 390)

                    Spacer()

                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("过滤规则…", text: $searchText)
                            .textFieldStyle(.plain)
                            .frame(width: 210)
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
                }
            }
            .padding(22)

            Divider()

            if selectedTab == .mine {
                myRulesList
            } else {
                subscriptionRulesList
            }
        }
        .background(AirNetCanvasBackground())
        .sheet(isPresented: $showCreateSheet) {
            RuleEditorSheet(
                availableTargets: store.availableRuleTargets,
                initialTarget: "DIRECT"
            ) { rule in
                Task { await store.addRule(rule, insertAtTop: true) }
            }
        }
        .sheet(item: $editingRule) { rule in
            RuleEditorSheet(
                availableTargets: store.availableRuleTargets,
                existingRule: rule
            ) { updated in
                Task { await store.updateRule(updated) }
            }
        }
    }

    private var ruleTesterCard: some View {
        CardContainer(accent: AirNetPalette.cyan, isHighlighted: evaluation != nil, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass.circle.fill")
                        .font(.title3)
                        .foregroundStyle(AirNetPalette.cyan)
                    TextField("分流命中测试器：输入任意网址、域名、IP 或 process:Safari，立刻查看走哪条规则…", text: $testQuery)
                        .textFieldStyle(.roundedBorder)
                    if !testQuery.isEmpty {
                        Button("清空") { testQuery = "" }
                            .controlSize(.small)
                    }
                }

                if let eval = evaluation {
                    HStack(spacing: 10) {
                        if let matched = eval.matchedRule {
                            Text(matched.source.displayLabel)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    (matched.source.isUser ? AirNetPalette.indigo : Color.secondary).opacity(0.18),
                                    in: Capsule()
                                )
                                .foregroundStyle(matched.source.isUser ? AirNetPalette.indigo : .secondary)

                            Text(eval.explanation)
                                .font(.caption)
                                .foregroundStyle(.primary)

                            Spacer()
                            TargetBadge(target: matched.target)
                        } else {
                            Image(systemName: "questionmark.circle")
                                .foregroundStyle(AirNetPalette.amber)
                            Text(eval.explanation)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    @ViewBuilder
    private var myRulesList: some View {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if store.userRules.isEmpty {
            ContentUnavailableView {
                Label("还没有自定义分流规则", systemImage: "arrow.triangle.branch")
            } description: {
                Text("点击右上角「新建分流规则」，或在「白名单管理」「实时连接」中一键添加。")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !q.isEmpty {
            let matched = store.userRules.filter {
                $0.value.localizedCaseInsensitiveContains(q)
                    || $0.target.localizedCaseInsensitiveContains(q)
                    || $0.note.localizedCaseInsensitiveContains(q)
                    || $0.matchType.rawValue.localizedCaseInsensitiveContains(q)
            }
            List {
                ForEach(matched) { rule in
                    myRuleRow(rule, index: nil)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        } else {
            List {
                ForEach(Array(store.userRules.enumerated()), id: \.element.id) { idx, rule in
                    myRuleRow(rule, index: idx + 1)
                        .listRowBackground(Color.clear)
                }
                .onMove { source, destination in
                    Task { await store.moveRules(from: source, to: destination) }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
    }

    private func myRuleRow(_ rule: UserRule, index: Int?) -> some View {
        HStack(spacing: 12) {
            if let index {
                HStack(spacing: 4) {
                    Image(systemName: "line.3.horizontal")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("#\(index)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, alignment: .trailing)
                }
            }

            Toggle("", isOn: Binding(
                get: { rule.isEnabled },
                set: { _ in Task { await store.toggleRule(id: rule.id) } }
            ))
            .toggleStyle(.switch)
            .tint(AirNetPalette.cyan)
            .controlSize(.small)
            .labelsHidden()

            MatchTypeTag(rawType: rule.matchType.rawValue)
                .frame(width: 100, alignment: .leading)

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

            TargetBadge(target: rule.target)

            Button {
                editingRule = rule
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help("编辑")

            Button(role: .destructive) {
                Task { await store.deleteRule(id: rule.id) }
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("删除")
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var subscriptionRulesList: some View {
        if filteredSubscriptionRules.isEmpty {
            ContentUnavailableView {
                Label("无匹配的订阅规则", systemImage: "doc.text.magnifyingglass")
            } description: {
                Text("当前订阅没有规则，或没有匹配筛选条件的规则。")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(filteredSubscriptionRules.prefix(500)) { rule in
                    HStack(spacing: 12) {
                        MatchTypeTag(rawType: rule.matchType)
                            .frame(width: 110, alignment: .leading)

                        Text(rule.value)
                            .font(.system(.callout, design: .monospaced))
                            .lineLimit(1)
                            .textSelection(.enabled)

                        Spacer()

                        TargetBadge(target: rule.target)

                        if let matchType = RuleMatchType(rawValue: rule.matchType) {
                            Menu("覆写") {
                                Button("在「我的规则」中覆写为直连") {
                                    let overrideRule = UserRule(
                                        matchType: matchType,
                                        value: rule.value,
                                        target: "DIRECT",
                                        note: "覆写订阅规则（原：\(rule.target)）"
                                    )
                                    Task { await store.addRule(overrideRule, insertAtTop: true) }
                                }
                                Button("在「我的规则」中覆写为强制代理") {
                                    let overrideRule = UserRule(
                                        matchType: matchType,
                                        value: rule.value,
                                        target: store.resolvedDefaultProxyTarget,
                                        note: "覆写订阅规则（原：\(rule.target)）"
                                    )
                                    Task { await store.addRule(overrideRule, insertAtTop: true) }
                                }
                                Button("在「我的规则」中覆写为屏蔽") {
                                    let overrideRule = UserRule(
                                        matchType: matchType,
                                        value: rule.value,
                                        target: "REJECT",
                                        note: "覆写订阅规则（原：\(rule.target)）"
                                    )
                                    Task { await store.addRule(overrideRule, insertAtTop: true) }
                                }
                            }
                            .controlSize(.small)
                            .frame(width: 68)
                        }
                    }
                    .padding(.vertical, 3)
                    .listRowBackground(Color.clear)
                }

                if filteredSubscriptionRules.count > 500 {
                    Text("仅展示前 500 条（共 \(filteredSubscriptionRules.count) 条），请使用上方搜索框精确查找。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
        }
    }
}
