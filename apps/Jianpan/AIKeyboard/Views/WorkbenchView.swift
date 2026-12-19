import SwiftUI

/// 主 App 工作台：联网生成回复/改写/翻译，并把结果写入共享容器供键盘读取（受限模式兜底）。
struct WorkbenchView: View {
    @EnvironmentObject var store: ConfigStore

    @State private var tab: KeyboardTab = .reply
    @State private var input: String = ""
    @State private var objectID: UUID?
    @State private var personaID: UUID?
    @State private var modeID: UUID?
    @State private var translateTarget: String = "English"
    @State private var isGenerating = false
    @State private var errorText: String?
    @State private var results: [String] = []
    @State private var insight: AnalysisInsight?
    @State private var resultTime: Date?
    @State private var copiedIndex: Int?

    private var personas: [Persona] {
        let list = store.config.personas.filter { $0.isEnabled }
        return list.isEmpty ? store.config.personas : list
    }

    private var modes: [ModeConfig] {
        let list = store.config.enabledModes(scope: ModeScope(tab: tab))
        return list.isEmpty ? store.config.modes.filter { $0.scope == ModeScope(tab: tab) } : list
    }

    private var objects: [ObjectProfile] {
        store.config.objects.isEmpty ? [ObjectProfile(name: "对方")] : store.config.objects
    }

    private var currentObject: ObjectProfile {
        if let id = objectID, let matched = store.config.objects.first(where: { $0.id == id }) {
            return matched
        }
        return store.selectedObject
    }

    private var currentPersona: Persona? {
        if let id = personaID, let matched = store.config.personas.first(where: { $0.id == id }) {
            return matched
        }
        return store.config.persona(id: nil)
    }

    private var currentMode: ModeConfig? {
        if let id = modeID, let matched = modes.first(where: { $0.id == id }) {
            return matched
        }
        return modes.first
    }

    private var inputTitle: String {
        switch tab {
        case .reply: return "把对方发来的最新消息粘贴到这里"
        case .rewrite: return "把要改写的句子写在这里"
        case .translate: return "把要翻译的内容写在这里"
        }
    }

    var body: some View {
        Form {
            Section {
                Picker("功能", selection: $tab) {
                    ForEach(KeyboardTab.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("对象 · 人设 · 场景") {
                Picker("对象", selection: $objectID) {
                    ForEach(objects) { object in
                        Text(object.name).tag(Optional(object.id))
                    }
                }
                Picker("人设", selection: $personaID) {
                    ForEach(personas) { persona in
                        Text(persona.name).tag(Optional(persona.id))
                    }
                }
                Picker("场景", selection: $modeID) {
                    ForEach(modes) { mode in
                        Text(mode.name).tag(Optional(mode.id))
                    }
                }
                if tab == .translate {
                    Picker("翻译成", selection: $translateTarget) {
                        ForEach(AppConfig.translateTargets, id: \.self) { target in
                            Text(target).tag(target)
                        }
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
                if let insight, !insight.isEmpty {
                    Section("洞察") {
                        insightRow(label: "情绪", value: insight.emotion)
                        insightRow(label: "潜台词", value: insight.subtext)
                        insightRow(label: "建议", value: insight.advice)
                    }
                }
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
                            insight = nil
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
            if objectID == nil {
                objectID = store.selectedObject.id
            }
            if personaID == nil {
                personaID = store.config.persona(id: nil)?.id
            }
        }
        .onChange(of: tab) { _ in
            modeID = modes.first?.id
        }
    }

    @ViewBuilder
    private func insightRow(label: String, value: String) -> some View {
        if !value.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .leading)
                Text(value).font(.system(size: 14))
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
            errorText = "API 配置不完整，请先到「设置 → 模型」填写 Base URL、API Key 和模型名"
            return
        }
        guard let persona = currentPersona, let mode = currentMode else {
            errorText = "没有可用的人设或场景"
            return
        }

        let cfg = store.config
        let selectedTab = tab
        let obj = currentObject
        let target = translateTarget
        isGenerating = true
        errorText = nil

        Task {
            do {
                let messages = PromptBuilder.buildMessages(
                    tab: selectedTab,
                    config: cfg,
                    persona: persona,
                    mode: mode,
                    object: obj,
                    input: text,
                    contextMessages: [],
                    sourceLanguage: "自动检测",
                    targetLanguage: target
                )
                let raw = try await APIClient.chat(
                    model: model,
                    messages: messages,
                    timeout: cfg.general.timeoutSeconds,
                    filterReasoning: cfg.promptTemplates.filterReasoning
                )
                let expected = max(1, cfg.replySettings.resultCount)
                var parsedInsight: AnalysisInsight?
                var items: [String] = []

                let nd = NDJSONParser.parseAll(raw, expectedCount: expected)
                if !nd.events.isEmpty {
                    let result = NDJSONParser.result(from: nd.events)
                    parsedInsight = result.insight
                    items = result.replies
                } else {
                    let parsed: ParsedResponse
                    if let fallback = nd.fallback {
                        parsed = fallback
                    } else {
                        parsed = try ResponseParser.parse(content: raw, expectedCount: expected, filterThinking: cfg.promptTemplates.filterReasoning)
                    }
                    switch parsed {
                    case .list(let list): items = list
                    case .plain(let plain): items = [plain]
                    }
                }
                SharedResults.save(tab: selectedTab, input: text, items: items, insight: parsedInsight)
                await MainActor.run {
                    isGenerating = false
                    insight = parsedInsight
                    results = items
                    resultTime = Date()
                }
            } catch {
                await MainActor.run {
                    isGenerating = false
                    errorText = error.localizedDescription
                }
            }
        }
    }
}
