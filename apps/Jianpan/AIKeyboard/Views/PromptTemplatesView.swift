import SwiftUI

struct PromptTemplatesView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var selectedKind: PromptKind = .rewrite

    enum PromptKind: String, CaseIterable, Identifiable {
        case system = "全局"
        case rewrite = "帮我改"
        case reply = "帮我回"
        case translate = "翻译"
        case rule = "解析"

        var id: String { rawValue }
    }

    var body: some View {
        Form {
            Section {
                Picker("编辑模板", selection: $selectedKind) {
                    ForEach(PromptKind.allCases) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
            }

            if selectedKind == .rule {
                Section("输出解析规则") {
                    TextEditor(text: store.templateBinding(\.outputRule))
                        .font(.system(size: 13))
                        .frame(minHeight: 130)
                    Toggle("过滤模型思考内容", isOn: store.templateBoolBinding(\.filterReasoning))
                    Text("开启后丢弃 reasoning / <think> 内容，只取最终答案；若最终答案为空按异常处理。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Toggle("非 JSON 时允许可编辑兜底", isOn: store.templateBoolBinding(\.allowNonJSONEditable))
                    Text("模型没有返回 JSON 数组时，过滤思考内容后放到可编辑文本区，手动修改后应用。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } else {
                Section("组装模板") {
                    TextEditor(text: templateBinding(for: selectedKind))
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minHeight: 250)
                }
                Section("可用变量") {
                    Text(variablesText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text("变量会在每次请求时自动替换。「模式/场景」已合并进人设：每个功能（帮我回 / 帮我改 / 翻译）的任务说明内置在程序里，对应 {{task_prompt}}（旧模板里的 {{mode_prompt}} 仍兼容）；人设描述在「我的人设」里改，对应 {{persona}}；对象档案对应 {{object_name}} / {{relationship}} / {{intimacy}}。NDJSON 输出格式由程序自动追加在末尾，无需手写。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                NavigationLink(destination: PromptJSONView()) {
                    Label("用 JSON 整包应用提示词（含任务 / 输出规则 / 读懂TA / 人设示例）", systemImage: "curlybraces")
                        .font(.system(size: 14, weight: .semibold))
                }
            }

            Section {
                Button("恢复默认模板") {
                    store.update { $0.promptTemplates = .default }
                }
                Button("保存") { store.save() }
            }
        }
        .navigationTitle("提示语模板")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var variablesText: String {
        "{{system}} {{input}} {{context}} {{persona}} {{object_name}} {{relationship}} {{intimacy}} {{task_prompt}} {{length}} {{tone}} {{emoji}} {{source_language}} {{target_language}} {{result_count}}"
    }

    private func templateBinding(for kind: PromptKind) -> Binding<String> {
        switch kind {
        case .system:
            return store.templateBinding(\.system)
        case .rewrite:
            return store.templateBinding(\.rewriteTemplate)
        case .reply:
            return store.templateBinding(\.replyTemplate)
        case .translate:
            return store.templateBinding(\.translationTemplate)
        case .rule:
            return store.templateBinding(\.outputRule)
        }
    }
}
