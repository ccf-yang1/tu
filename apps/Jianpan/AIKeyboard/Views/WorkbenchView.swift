import SwiftUI

/// 主 App 工作台：联网生成回复/改写/翻译，并把结果写入共享容器供键盘读取。
struct WorkbenchView: View {
    @EnvironmentObject var store: ConfigStore

    @State private var tab: KeyboardTab = .reply
    @State private var input: String = ""
    @State private var personaID: UUID?
    @State private var modeID: UUID?
    @State private var isGenerating = false
    @State private var errorText: String?
    @State private var results: [String] = []
    @State private var resultTime: Date?
    @State private var copiedIndex: Int?

    private var personas: [Persona] {
        let list = store.config.personas.filter { $0.isEnabled }
        return list.isEmpty ? store.config.personas : list
    }

    private var modes: [ModeConfig] {
        let list = store.config.enabledModes()
        return list.isEmpty ? store.config.modes : list
    }

    private var currentPersona: Persona? {
        store.config.persona(id: personaID)
    }

    private var currentMode: ModeConfig? {
        if let id = modeID, let matched = modes.first(where: { $0.id == id }) {
            return matched
        }
        return modes.first
    }

    private var inputTitle: String {
        switch tab {
        case .reply: return "把对方发来的消息粘贴到这里"
        case .rewrite: return "把要改写的句子写在这里"
        case .translate: return "把要翻译的内容写在这里"
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("功能", selection: $tab) {
                    ForEach(KeyboardTab.allCases) { t in
                        Text(t.title).tag(t)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("人设与模式") {
                Picker("人设", selection: $personaID) {
                    ForEach(personas) { p in
                        Text(p.name).tag(Optional(p.id))
                    }
                }
                Picker("模式", selection: $modeID) {
                    ForEach(modes) { m in
                        Text(m.name).tag(Optional(m.id))
                    }
                }
            }

            Section {
                TextEditor(text: $input)
                    .frame(minHeight: 110)
                HStack {
                    Button("读取剪贴板") {
                        if let s = UIPasteboard.general.string {
                            input = s
                        }
                    }
                    Spacer()
                    if !input.isEmpty {
                        Button("清空") { input = "" }
                    }
                }
            } header: {
                Text(inputTitle)
            }

            Section {
                if isGenerating {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在生成…")
                    }
                } else {
                    Button {
                        generate()
                    } label: {
                        Text("生成").font(.system(size: 15, weight: .semibold))
                    }
                }
                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12))
                        .foregroundStyle(.red)
                }
            } footer: {
                Text("生成结果会同时写入共享容器：切到任意输入框打开「AI 聊天键盘」，结果会直接显示在键盘里，点一下即可插入。")
            }

            if !results.isEmpty {
                Section {
                    ForEach(Array(results.enumerated()), id: \.offset) { index, item in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(item)
                                .font(.system(size: 15))
                                .textSelection(.enabled)
                            HStack {
                                Spacer()
                                Button(copiedIndex == index ? "已复制" : "复制") {
                                    UIPasteboard.general.string = item
                                    copiedIndex = index
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        if copiedIndex == index { copiedIndex = nil }
                                    }
                                }
                                .font(.system(size: 12, weight: .semibold))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    HStack {
                        Text(resultHeader)
                        Spacer()
                        Button("清空所有回答") {
                            results = []
                            resultTime = nil
                            copiedIndex = nil
                            SharedResults.clear()
                        }
                        .font(.system(size: 12, weight: .semibold))
                    }
                }
            }
        }
        .navigationTitle("工作台")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if personaID == nil {
                personaID = store.config.persona(id: nil)?.id
            }
            if modeID == nil {
                modeID = modes.first?.id
            }
        }
    }

    private var resultHeader: String {
        guard let resultTime else { return "生成结果" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return "生成结果 · \(formatter.string(from: resultTime))"
    }

    private func generate() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            errorText = "先输入或粘贴内容"
            return
        }
        guard let model = store.config.defaultModel(),
              !model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !model.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              model.chatCompletionsURL() != nil else {
            errorText = "API 配置不完整，请先到「设置 → API 配置」填写 Base URL、API Key 和模型名"
            return
        }
        guard let persona = currentPersona, let mode = currentMode else {
            errorText = "没有可用的人设或模式"
            return
        }

        let cfg = store.config
        let selectedTab = tab
        isGenerating = true
        errorText = nil

        Task {
            do {
                let messages = PromptBuilder.buildMessages(
                    tab: selectedTab,
                    config: cfg,
                    persona: persona,
                    mode: mode,
                    input: text,
                    contextMessages: selectedTab == .reply ? [text] : []
                )
                let raw = try await APIClient.chat(
                    model: model,
                    messages: messages,
                    timeout: cfg.general.timeoutSeconds,
                    filterReasoning: cfg.promptTemplates.filterReasoning
                )
                let parsed = try ResponseParser.parse(
                    content: raw,
                    expectedCount: cfg.replySettings.resultCount,
                    filterThinking: cfg.promptTemplates.filterReasoning
                )
                let items: [String]
                switch parsed {
                case .list(let list): items = list
                case .plain(let plain): items = [plain]
                }
                SharedResults.save(tab: selectedTab, input: text, items: items)
                DispatchQueue.main.async {
                    isGenerating = false
                    results = items
                    resultTime = Date()
                }
            } catch {
                DispatchQueue.main.async {
                    isGenerating = false
                    errorText = error.localizedDescription
                }
            }
        }
    }
}
