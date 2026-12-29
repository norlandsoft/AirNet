import SwiftUI
import AirNetCore

struct RuleEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    let availableTargets: [String]
    let existingRule: UserRule?
    let initialTarget: String
    let onSave: (UserRule) -> Void

    @State private var matchType: RuleMatchType
    @State private var value: String
    @State private var target: String
    @State private var noResolve: Bool
    @State private var isEnabled: Bool
    @State private var note: String

    init(
        availableTargets: [String],
        existingRule: UserRule? = nil,
        initialTarget: String = "DIRECT",
        onSave: @escaping (UserRule) -> Void
    ) {
        self.availableTargets = availableTargets
        self.existingRule = existingRule
        self.initialTarget = initialTarget
        self.onSave = onSave

        _matchType = State(initialValue: existingRule?.matchType ?? .domainSuffix)
        _value = State(initialValue: existingRule?.value ?? "")
        _target = State(initialValue: existingRule?.target ?? initialTarget)
        _noResolve = State(initialValue: existingRule?.noResolve ?? false)
        _isEnabled = State(initialValue: existingRule?.isEnabled ?? true)
        _note = State(initialValue: existingRule?.note ?? "")
    }

    private var previewLine: String {
        let temp = UserRule(
            matchType: matchType,
            value: value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "<待填写>" : value,
            target: target,
            noResolve: noResolve
        )
        return temp.clashRuleString()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(existingRule == nil ? "新建分流规则" : "编辑分流规则")
                    .font(.title3.bold())
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)

            Divider()

            Form {
                Picker("匹配条件", selection: $matchType) {
                    ForEach(RuleMatchType.allCases) { type in
                        Text("\(type.displayName) (\(type.rawValue))").tag(type)
                    }
                }
                .onChange(of: matchType) { _, newType in
                    noResolve = newType.supportsNoResolve
                }

                TextField("匹配内容", text: $value, prompt: Text(matchType.placeholder))
                    .textFieldStyle(.roundedBorder)

                Picker("流量去向", selection: $target) {
                    ForEach(availableTargets, id: \.self) { t in
                        Text(labelForTarget(t)).tag(t)
                    }
                }

                if matchType.supportsNoResolve {
                    Toggle("跳过 DNS 解析（no-resolve，推荐开启）", isOn: $noResolve)
                }

                TextField("备注（可选）", text: $note, prompt: Text("例如：公司内网 / 国内银行 / 常用工具"))
                    .textFieldStyle(.roundedBorder)

                Toggle("启用此规则", isOn: $isEnabled)

                LabeledContent("最终生效规则") {
                    Text(previewLine)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Spacer()
                Button("保存并立即生效") {
                    let cleanValue = sanitizeValue()
                    guard !cleanValue.isEmpty else { return }
                    let rule = UserRule(
                        id: existingRule?.id ?? UUID(),
                        matchType: matchType,
                        value: cleanValue,
                        target: target,
                        noResolve: noResolve,
                        isEnabled: isEnabled,
                        note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                        createdAt: existingRule?.createdAt ?? Date()
                    )
                    onSave(rule)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 500, height: 420)
    }

    private func labelForTarget(_ t: String) -> String {
        switch t.uppercased() {
        case "DIRECT": return "直连白名单（DIRECT）"
        case "REJECT": return "拦截屏蔽（REJECT）"
        case "PROXY": return "默认代理（PROXY）"
        default: return "策略组：\(t)"
        }
    }

    private func sanitizeValue() -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if (matchType == .domainSuffix || matchType == .domain),
           let parsed = RuleInputParser.parse(trimmed, preferRootDomain: false) {
            return parsed.value
        }
        if matchType == .ipCIDR, let cidr = RuleInputParser.parseIPv4OrCIDR(trimmed) {
            return cidr
        }
        return trimmed
    }
}

struct BatchAddRulesSheet: View {
    @Environment(\.dismiss) private var dismiss

    let availableTargets: [String]
    let defaultTarget: String
    let onImport: (String, String, Bool, String) -> Void

    @State private var rawText: String = ""
    @State private var target: String
    @State private var preferRootDomain: Bool = false
    @State private var note: String = ""

    init(
        availableTargets: [String],
        defaultTarget: String,
        onImport: @escaping (String, String, Bool, String) -> Void
    ) {
        self.availableTargets = availableTargets
        self.defaultTarget = defaultTarget
        self.onImport = onImport
        _target = State(initialValue: defaultTarget)
    }

    private var previewCount: Int {
        RuleInputParser.parseBatch(rawText, target: target, preferRootDomain: preferRootDomain).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("批量添加规则")
                        .font(.title3.bold())
                    Text("每行一个域名、网址、IP 网段或应用名（支持直接粘贴 Clash 规则行）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            TextEditor(text: $rawText)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 170)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                )

            HStack(spacing: 16) {
                Picker("去向", selection: $target) {
                    ForEach(availableTargets, id: \.self) { t in
                        Text(t).tag(t)
                    }
                }
                .frame(width: 220)

                Toggle("自动提取主域名", isOn: $preferRootDomain)
                Spacer()
            }

            TextField("统一备注（可选）", text: $note)
                .textFieldStyle(.roundedBorder)

            HStack {
                Text("已识别 \(previewCount) 条有效规则")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("导入并生效") {
                    onImport(rawText, target, preferRootDomain, note)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(previewCount == 0)
            }
        }
        .padding(20)
        .frame(width: 560, height: 390)
    }
}
