import SwiftUI
import UIKit

struct PromptJSONView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var jsonText: String = ""
    @State private var statusText: String = ""
    @State private var statusIsError = false
    @State private var didLoad = false

    var body: some View {
        Form {
            Section {
                Text("把提示词包 JSON 粘贴到下面，点「应用 JSON」即可更新配置（模板、任务说明、输出格式、读懂TA、人设示例），不用重新构建 App。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("只写想改的字段也可以（局部覆盖）；没写的字段保持当前值。JSON 可带 ```json 代码块。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Section("提示词 JSON") {
                TextEditor(text: $jsonText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .frame(minHeight: 320)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                HStack {
                    Button("从剪贴板粘贴") { pasteFromClipboard() }
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button("复制当前配置") { copyCurrentConfig() }
                        .font(.system(size: 13, weight: .semibold))
                }
                Button("载入当前配置到编辑框") {
                    jsonText = PromptPack.exportJSON(config: store.config)
                    setStatus("已载入当前配置（当前的 PromptTemplates + PromptPack + 人设）。", error: false)
                }
                .font(.system(size: 13, weight: .semibold))
            }

            Section {
                Button {
                    applyJSON()
                } label: {
                    Text("应用 JSON")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                if !statusText.isEmpty {
                    Text(statusText)
                        .font(.system(size: 12))
                        .foregroundStyle(statusIsError ? .red : .green)
                        .textSelection(.enabled)
                }
            }

            Section("恢复") {
                Button("清除 JSON 覆盖（恢复内置默认）") {
                    store.update { cfg in
                        cfg.promptPack = nil
                        cfg.promptTemplates = .default
                    }
                    jsonText = PromptPack.exportJSON(config: store.config)
                    setStatus("已清除 JSON 覆盖：模板与提示词包恢复内置默认（人设示例保持当前内容）。", error: false)
                }
                Text("只恢复模板类配置，不会动人设描述/示例、对象、模型等。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("JSON 字段速查") {
                Text(fieldHelp)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("JSON 应用提示词")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            jsonText = PromptPack.exportJSON(config: store.config)
        }
    }

    private var fieldHelp: String {
        """
        {
          "format": "jianpan-prompts",
          "version": 1,
          "system": "全局 system（帮我回/帮我改）",
          "replyTemplate": "帮我回模板，必须含 {{input}}",
          "rewriteTemplate": "帮我改模板，必须含 {{input}}",
          "translateTemplate": "翻译模板，必须含 {{input}}",
          "personaExampleLabel": "人设示例注入，支持 {{example}}",
          "translateSystem": "翻译请求独立 system",
          "replyTask": "帮我回任务说明",
          "replyRequirement": "帮我回输出要求",
          "rewriteTask": "帮我改任务说明",
          "rewriteRequirement": "帮我改输出要求",
          "translateTask": "翻译任务说明",
          "translateRequirement": "翻译输出要求",
          "outputReplyWithInsight": "帮我回含洞察的输出规则，支持 {{count}}",
          "outputReply": "帮我回不含洞察的输出规则",
          "outputRewrite": "帮我改的输出规则",
          "outputTranslate": "翻译的输出规则",
          "analyzeSystem": "读懂TA 的 system",
          "analyzeUserTemplate": "读懂TA 的 user 模板，支持 {{name}} {{relation}} {{intimacy}} {{context}} {{input}}",
          "analyzeOutput": "读懂TA 的输出规则",
          "variationReply": "换一批后缀，支持 {{round}}",
          "variationAnalyze": "重新分析后缀，支持 {{round}}",
          "multiMessageNote": "帮我回的多条消息说明",
          "personas": [
            {"name": "高情商", "personaDescription": "…", "exampleMessage": "…"}
          ]
        }
        模板可用变量：{{system}} {{input}} {{context}} {{persona}} {{object_name}} {{relationship}} {{intimacy}} {{task_prompt}} {{length}} {{tone}} {{emoji}} {{source_language}} {{target_language}} {{result_count}}
        人设按 name 匹配当前已有项，只更新描述 / 示例 / emoji；没有同名项会跳过并在结果里提示。
        """
    }

    private func pasteFromClipboard() {
        if let text = UIPasteboard.general.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            jsonText = text
            setStatus("已从剪贴板粘贴 \(text.count) 个字符，点「应用 JSON」生效。", error: false)
        } else {
            setStatus("剪贴板里没有文本（若弹出了允许粘贴，请先点允许再试一次）。", error: true)
        }
    }

    private func copyCurrentConfig() {
        let text = PromptPack.exportJSON(config: store.config)
        UIPasteboard.general.string = text
        setStatus("已复制当前配置 JSON（\(text.count) 字符），可粘贴到备忘录里改完再粘回来。", error: false)
    }

    private func applyJSON() {
        var copy = store.config
        do {
            let result = try PromptPack.applyJSON(jsonText, to: &copy)
            store.config = copy
            jsonText = PromptPack.exportJSON(config: copy)
            setStatus(result.summary, error: false)
        } catch {
            setStatus((error as? LocalizedError)?.errorDescription ?? error.localizedDescription, error: true)
        }
    }

    private func setStatus(_ text: String, error: Bool) {
        statusText = text
        statusIsError = error
    }
}
