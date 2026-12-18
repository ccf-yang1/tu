import Foundation

enum KeyboardTab: String, Codable, CaseIterable, Identifiable {
    case reply
    case rewrite
    case translate

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reply: return "帮我回"
        case .rewrite: return "帮我改"
        case .translate: return "翻译"
        }
    }
}

struct APIModel: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var baseURL: String
    var apiKey: String
    var modelName: String
    var isDefault: Bool = false

    func chatCompletionsURL() -> URL? {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard !base.isEmpty else { return nil }
        if base.hasSuffix("/chat/completions") {
            return URL(string: base)
        }
        return URL(string: base + "/chat/completions")
    }
}

struct ModeConfig: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var prompt: String
    var outputRequirement: String
    var colorHex: String
    var isEnabled: Bool = true
    var modelID: UUID? = nil
}

struct Persona: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var role: String
    var personaDescription: String
    var exampleMessage: String
    var isEnabled: Bool = true
    var modelID: UUID? = nil
}

struct PromptTemplates: Codable, Equatable {
    var system: String
    var rewriteTemplate: String
    var replyTemplate: String
    var translationTemplate: String
    var filterReasoning: Bool = true
    var allowNonJSONEditable: Bool = true
    var outputRule: String

    static let defaultSystem = "你是一个中文聊天助手。只输出最终结果，不要解释过程，不要复述提示词，不要编造原文没有的事实。语气自然、正能量。"

    static let defaultRewriteTemplate = """
    {{system}}

    【人设】{{persona}}
    【关系】{{relationship}} · 亲密度 {{intimacy}}
    【任务】{{mode_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【上下文】{{context}}
    【原文】
    {{input}}

    输出 {{result_count}} 条结果，JSON 字符串数组，只输出 JSON。
    """

    /// v2.2 之前的默认回复模板，用于升级时自动迁移到新文案
    static let legacyDefaultReplyTemplate = """
    {{system}}

    【人设】{{persona}}
    【关系】{{relationship}} · 亲密度 {{intimacy}}
    【任务】{{mode_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【对话上下文】
    {{context}}
    【输入框草稿】{{input}}

    根据上下文生成 {{result_count}} 条可直接发送的回复，JSON 字符串数组，只输出 JSON。
    """

    static let defaultReplyTemplate = """
    {{system}}

    【人设】{{persona}}
    【关系】{{relationship}} · 亲密度 {{intimacy}}
    【任务】{{mode_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【对方消息（来自剪贴板 / 上下文）】
    {{context}}
    【本次要回复的内容】{{input}}

    请针对【本次要回复的内容】结合上下文，生成 {{result_count}} 条可直接发送的回复，JSON 字符串数组，只输出 JSON。
    """

    static let defaultTranslationTemplate = """
    {{system}}

    【人设】{{persona}}
    【任务】{{mode_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【源语言】{{source_language}} → 【目标语言】{{target_language}}
    【原文】
    {{input}}

    输出 {{result_count}} 条译文，JSON 字符串数组，只输出 JSON。
    """

    static let defaultOutputRule = """
    优先按 JSON 字符串数组解析；解析失败时过滤思考内容后，放入可编辑文本区供手动修改后应用；若过滤后为空，按“模型返回为空”处理。
    """

    static let `default` = PromptTemplates(
        system: defaultSystem,
        rewriteTemplate: defaultRewriteTemplate,
        replyTemplate: defaultReplyTemplate,
        translationTemplate: defaultTranslationTemplate,
        filterReasoning: true,
        allowNonJSONEditable: true,
        outputRule: defaultOutputRule
    )
}

struct ReplySettings: Codable, Equatable {
    var defaultPersonaID: UUID?
    var relationship: String = "朋友"
    var intimacy: Double = 0.6
    var length: Double = 0.5
    var tone: Double = 0.45
    var emojiCount: Double = 0.25
    var resultCount: Int = 4
    var rememberSelected: Bool = true
    var insertReply: Bool = true
}

struct GeneralSettings: Codable, Equatable {
    var autoReadClipboard: Bool = true
    var keepContext: Bool = true
    var maxContextItems: Int = 5
    var timeoutSeconds: Double = 10
    var maxInputChars: Int = 2000
}

struct AppConfig: Codable, Equatable {
    var models: [APIModel]
    var modes: [ModeConfig]
    var personas: [Persona]
    var promptTemplates: PromptTemplates
    var replySettings: ReplySettings
    var general: GeneralSettings

    static let relationships = ["陌生人", "朋友", "熟悉", "恋人", "职场"]

    static func makeDefault() -> AppConfig {
        let model = APIModel(
            name: "我的模型",
            baseURL: "https://api.example.com/v1",
            apiKey: "",
            modelName: "deepseek-chat",
            isDefault: true
        )

        let modes = [
            ModeConfig(
                name: "逻辑",
                prompt: "重新组织句子顺序，理顺因果和转折，保留原意，不添加原文没有的信息。",
                outputRequirement: "只输出改写后的文本，不要解释或加引号。",
                colorHex: "#5B5CF0"
            ),
            ModeConfig(
                name: "流畅",
                prompt: "改掉拗口、重复、口语赘余，让表达顺滑自然，保留原意。",
                outputRequirement: "只输出改写后的文本，不要解释或加引号。",
                colorHex: "#30B15B"
            ),
            ModeConfig(
                name: "格式",
                prompt: "整理分段、标点、列表，让消息清晰易读，保留原意。",
                outputRequirement: "只输出改写后的文本，不要解释或加引号。",
                colorHex: "#E08A1E"
            ),
            ModeConfig(
                name: "简短礼貌",
                prompt: "压缩到 1~2 句，语气礼貌克制，保留核心意思。",
                outputRequirement: "只输出改写后的文本，不要解释或加引号。",
                colorHex: "#8A7CFF"
            )
        ]

        let personas = [
            Persona(name: "高情商", role: "日常聊天", personaDescription: "体贴、会接话、照顾对方感受，表达自然不生硬。", exampleMessage: ""),
            Persona(name: "幽默", role: "朋友闲聊", personaDescription: "轻松吐槽、偶尔玩梗、不油腻。", exampleMessage: ""),
            Persona(name: "正能量", role: "鼓励支持", personaDescription: "积极乐观、真诚鼓励、少抱怨。", exampleMessage: ""),
            Persona(name: "职场", role: "同事/客户", personaDescription: "简洁专业、有分寸、少情绪词。", exampleMessage: ""),
            Persona(name: "朋友", role: "熟人聊天", personaDescription: "随意自然、短句为主、不要太客套。", exampleMessage: ""),
            Persona(name: "我本人", role: "自定义", personaDescription: "直接、短句为主，少用感叹号；偶尔自嘲；不主动用表情包。", exampleMessage: "行，我晚点看下，有问题再喊你")
        ]

        var reply = ReplySettings()
        reply.defaultPersonaID = personas.first?.id

        return AppConfig(
            models: [model],
            modes: modes,
            personas: personas,
            promptTemplates: .default,
            replySettings: reply,
            general: GeneralSettings()
        )
    }

    func defaultModel() -> APIModel? {
        models.first(where: { $0.isDefault }) ?? models.first
    }

    func model(for mode: ModeConfig?) -> APIModel? {
        if let id = mode?.modelID, let matched = models.first(where: { $0.id == id }) {
            return matched
        }
        return defaultModel()
    }

    func persona(id: UUID?) -> Persona? {
        if let id = id, let matched = personas.first(where: { $0.id == id }) {
            return matched
        }
        if let defaultID = replySettings.defaultPersonaID,
           let matched = personas.first(where: { $0.id == defaultID }) {
            return matched
        }
        return personas.first(where: { $0.isEnabled }) ?? personas.first
    }

    func enabledModes() -> [ModeConfig] {
        modes.filter { $0.isEnabled }
    }
}
