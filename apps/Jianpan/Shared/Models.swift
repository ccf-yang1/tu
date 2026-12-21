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

struct Persona: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var role: String
    var personaDescription: String
    var exampleMessage: String
    var isEnabled: Bool = true
    var modelID: UUID? = nil
    /// 键盘人设卡片上显示的 emoji（预设人设自带）
    var emoji: String = "💬"
    /// 是否为内置预设（从 Lovekey 风格人设预设初始化，可复用/可改）
    var isPreset: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, name, role, personaDescription, exampleMessage, isEnabled, modelID, emoji, isPreset
    }

    init(
        id: UUID = UUID(),
        name: String,
        role: String,
        personaDescription: String,
        exampleMessage: String,
        isEnabled: Bool = true,
        modelID: UUID? = nil,
        emoji: String = "💬",
        isPreset: Bool = false
    ) {
        self.id = id
        self.name = name
        self.role = role
        self.personaDescription = personaDescription
        self.exampleMessage = exampleMessage
        self.isEnabled = isEnabled
        self.modelID = modelID
        self.emoji = emoji
        self.isPreset = isPreset
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "未命名"
        role = try c.decodeIfPresent(String.self, forKey: .role) ?? ""
        personaDescription = try c.decodeIfPresent(String.self, forKey: .personaDescription) ?? ""
        exampleMessage = try c.decodeIfPresent(String.self, forKey: .exampleMessage) ?? ""
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        modelID = try c.decodeIfPresent(UUID.self, forKey: .modelID)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji) ?? "💬"
        isPreset = try c.decodeIfPresent(Bool.self, forKey: .isPreset) ?? false
    }
}

/// v2：对象档案（“对谁聊”）。人设（“我是谁”）与人设参数分离。
struct ObjectProfile: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var relation: String = "朋友"
    var intimacy: Double = 0.6
    var note: String = ""
    var personaID: UUID? = nil
    var lastUsedAt: Double = 0
}

enum AIRequestKind: String {
    /// 按人设生成可直接发送的回复 / 改写 / 译文
    case reply
    /// 「读懂TA」：只分析对方的潜在含义、心理和诉求，不套用人设语气
    case analyze
}

/// v2：帮我回的洞察（对应 IPA 的 psychological_analysis / strategy）
/// v2.12 起新增「读懂TA」专用字段：meaning / psychology / wants
struct AnalysisInsight: Codable, Equatable {
    var emotion: String = ""
    var subtext: String = ""
    var advice: String = ""
    /// 潜在含义 / 潜台词（读懂TA）
    var meaning: String = ""
    /// 对方的心理表达（为什么这样说、在意什么）
    var psychology: String = ""
    /// 对方真正想要什么 / 期待你怎么回应
    var wants: String = ""

    enum CodingKeys: String, CodingKey {
        case emotion, subtext, advice, meaning, psychology, wants
    }

    init(
        emotion: String = "",
        subtext: String = "",
        advice: String = "",
        meaning: String = "",
        psychology: String = "",
        wants: String = ""
    ) {
        self.emotion = emotion
        self.subtext = subtext
        self.advice = advice
        self.meaning = meaning
        self.psychology = psychology
        self.wants = wants
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        emotion = try c.decodeIfPresent(String.self, forKey: .emotion) ?? ""
        subtext = try c.decodeIfPresent(String.self, forKey: .subtext) ?? ""
        advice = try c.decodeIfPresent(String.self, forKey: .advice) ?? ""
        meaning = try c.decodeIfPresent(String.self, forKey: .meaning) ?? ""
        psychology = try c.decodeIfPresent(String.self, forKey: .psychology) ?? ""
        wants = try c.decodeIfPresent(String.self, forKey: .wants) ?? ""
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isEmpty: Bool {
        trimmed(emotion).isEmpty
            && trimmed(subtext).isEmpty
            && trimmed(advice).isEmpty
            && trimmed(meaning).isEmpty
            && trimmed(psychology).isEmpty
            && trimmed(wants).isEmpty
    }

    /// 兼容旧字段：分析内容优先用 meaning，其次 subtext
    var resolvedMeaning: String {
        trimmed(meaning).isEmpty ? subtext : meaning
    }
}

struct ReplyResult: Codable, Equatable {
    var insight: AnalysisInsight?
    var replies: [String]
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

    // v2 默认模板 -------------------------------------------------------

    static let defaultRewriteTemplate = """
    {{system}}

    【我的人设】{{persona}}
    【对象】{{object_name}} · 关系 {{relationship}} · 亲密度 {{intimacy}}
    【任务】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【原文】
    {{input}}
    """

    static let defaultReplyTemplate = """
    {{system}}

    【我的人设】{{persona}}
    【对方】{{object_name}} · 关系 {{relationship}} · 亲密度 {{intimacy}}
    【回复场景】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【之前的对话】
    {{context}}
    【最新这条对方消息】
    {{input}}

    请结合之前的对话，针对【最新这条对方消息】生成 {{result_count}} 条可直接发送的回复。
    """

    static let defaultTranslationTemplate = """
    {{system}}

    【我的人设】{{persona}}
    【任务】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【源语言】{{source_language}} → 【目标语言】{{target_language}}
    【原文】
    {{input}}

    请输出 {{result_count}} 条译文候选。
    """

    static let defaultOutputRule = """
    流式返回按 NDJSON 逐行解析（每行一个 JSON 对象：insight / reply）；一个事件都没有时回落到旧的 JSON 数组 / 纯文本解析；非 JSON 且允许兜底时放到可编辑文本区，手动修改后再应用；如果过滤思考内容后为空，按“模型返回为空”处理。
    """

    // v1（以及更早）默认模板：仅用于覆盖安装后的自动升级 --------

    static let legacyDefaultReplyTemplate = """
    {{system}}

    【人设】{{persona}}
    【关系】{{relationship}} · 亲密度 {{intimacy}}
    【任务】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【对话上下文】
    {{context}}
    【输入框草稿】{{input}}

    根据上下文生成 {{result_count}} 条可直接发送的回复，JSON 字符串数组，只输出 JSON。
    """

    static let v1DefaultReplyTemplate = """
    {{system}}

    【人设】{{persona}}
    【关系】{{relationship}} · 亲密度 {{intimacy}}
    【任务】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【对方消息（来自剪贴板 / 上下文）】
    {{context}}
    【本次要回复的内容】{{input}}

    请针对【本次要回复的内容】结合上下文，生成 {{result_count}} 条可直接发送的回复，JSON 字符串数组，只输出 JSON。
    """

    static let v1DefaultRewriteTemplate = """
    {{system}}

    【人设】{{persona}}
    【关系】{{relationship}} · 亲密度 {{intimacy}}
    【任务】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【上下文】{{context}}
    【原文】
    {{input}}

    输出 {{result_count}} 条结果，JSON 字符串数组，只输出 JSON。
    """

    static let v1DefaultTranslationTemplate = """
    {{system}}

    【人设】{{persona}}
    【任务】{{task_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【源语言】{{source_language}} → 【目标语言】{{target_language}}
    【原文】
    {{input}}

    输出 {{result_count}} 条译文，JSON 字符串数组，只输出 JSON。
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
    // v2 新增（旧配置缺字段时走 decodeIfPresent 默认值）
    var autoGenerateReply: Bool = true
    var showInsight: Bool = true
    var streamIdleTimeout: Double = 20
    var translateTarget: String = "English"

    enum CodingKeys: String, CodingKey {
        case autoReadClipboard, keepContext, maxContextItems, timeoutSeconds, maxInputChars
        case autoGenerateReply, showInsight, streamIdleTimeout, translateTarget
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autoReadClipboard = try c.decodeIfPresent(Bool.self, forKey: .autoReadClipboard) ?? true
        keepContext = try c.decodeIfPresent(Bool.self, forKey: .keepContext) ?? true
        maxContextItems = try c.decodeIfPresent(Int.self, forKey: .maxContextItems) ?? 5
        timeoutSeconds = try c.decodeIfPresent(Double.self, forKey: .timeoutSeconds) ?? 10
        maxInputChars = try c.decodeIfPresent(Int.self, forKey: .maxInputChars) ?? 2000
        autoGenerateReply = try c.decodeIfPresent(Bool.self, forKey: .autoGenerateReply) ?? true
        showInsight = try c.decodeIfPresent(Bool.self, forKey: .showInsight) ?? true
        streamIdleTimeout = try c.decodeIfPresent(Double.self, forKey: .streamIdleTimeout) ?? 20
        translateTarget = try c.decodeIfPresent(String.self, forKey: .translateTarget) ?? "English"
    }
}

struct AppConfig: Codable, Equatable {
    /// v3：去掉「模式/场景」，只保留「人设 + 对象」；人设自带风格与绑定模型
    var schemaVersion: Int = 3
    var models: [APIModel]
    var personas: [Persona]
    var objects: [ObjectProfile] = []
    var promptTemplates: PromptTemplates
    /// v2.16：JSON 导入的提示词包（nil = 使用内置默认；字段级局部覆盖）
    var promptPack: PromptPack? = nil
    var replySettings: ReplySettings
    var general: GeneralSettings
    /// 用户手动删除过的预设人设名称（墓碑）：避免每次启动 normalize 时又把删掉的预设补回来
    var deletedPresetNames: [String] = []
    /// 预设人设自动初始化版本：>=1 表示已完成过首次补齐，之后缺失的预设视为用户主动删除
    var presetSeedingVersion: Int = 0

    static let relationships = ["陌生人", "朋友", "熟悉", "恋人", "职场"]
    static let translateTargets = ["English", "日本語", "한국어", "繁體中文", "中文"]

    enum CodingKeys: String, CodingKey {
        case schemaVersion, models, personas, objects, promptTemplates, promptPack, replySettings, general, deletedPresetNames, presetSeedingVersion
    }

    init(
        schemaVersion: Int = 3,
        models: [APIModel],
        personas: [Persona],
        objects: [ObjectProfile] = [],
        promptTemplates: PromptTemplates,
        promptPack: PromptPack? = nil,
        replySettings: ReplySettings,
        general: GeneralSettings
    ) {
        self.schemaVersion = schemaVersion
        self.models = models
        self.personas = personas
        self.objects = objects
        self.promptTemplates = promptTemplates
        self.promptPack = promptPack
        self.replySettings = replySettings
        self.general = general
    }

    /// v1 配置没有 schemaVersion / objects：宽松解码，缺省按 v1 处理
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        models = try c.decodeIfPresent([APIModel].self, forKey: .models) ?? []
        personas = try c.decodeIfPresent([Persona].self, forKey: .personas) ?? []
        objects = try c.decodeIfPresent([ObjectProfile].self, forKey: .objects) ?? []
        promptTemplates = try c.decodeIfPresent(PromptTemplates.self, forKey: .promptTemplates) ?? .default
        promptPack = (try? c.decodeIfPresent(PromptPack.self, forKey: .promptPack)) ?? nil
        replySettings = try c.decodeIfPresent(ReplySettings.self, forKey: .replySettings) ?? ReplySettings()
        general = try c.decodeIfPresent(GeneralSettings.self, forKey: .general) ?? GeneralSettings()
        deletedPresetNames = try c.decodeIfPresent([String].self, forKey: .deletedPresetNames) ?? []
        presetSeedingVersion = try c.decodeIfPresent(Int.self, forKey: .presetSeedingVersion) ?? 0
    }

    /// 内置预设人设（参考 Lovekey 的人设/风格预设：高情商、成熟稳重、活跃气氛…），
    /// 可直接复用/复制/修改，也可在键盘 AI 面板点一下直接用该人设生成。
    /// 已下线「暖男 / 暧昧拉扯 / 情场高手」三个预设。
    static func presetPersonas() -> [Persona] {
        let seeds: [(String, String, String, String)] = [
            ("高情商", "🍬", "先接住对方情绪，再自然表达自己的想法；说话让人舒服、有分寸，不敷衍、不说教、不油腻。", "听起来你今天真的挺累的，先歇会儿，剩下的事我来帮你盯着。"),
            ("成熟稳重", "🧥", "情绪稳定、可靠、不轻浮；表达简洁有条理，答应的事有回应，不画大饼、不玩消失。", "别急，这事我来处理。有进展我第一时间告诉你。"),
            ("活跃气氛", "👏", "会抛梗也会接梗，节奏轻快有参与感；多用具体画面和轻微夸张制造笑点，不冷场也不尴尬。", "这波操作可以写进年度名场面了，我先把最佳气氛组奖颁给你。"),
            ("高能回复", "💯", "金句感强、有记忆点、带一点行动力；一句话说到点子上，不啰嗦，不堆砌网络词。", "你不用一直很厉害，你只要知道，我这里永远给你留着位置。"),
            ("心动狙击", "😘", "精准捕捉细节并轻轻放大，撩在分寸里；真诚夸赞加一点点暧昧，不油腻、不越界。", "你刚才那句话我反复看了两遍，好像被你不小心戳中了。"),
            ("幽默", "😆", "轻松幽默、会自嘲、会玩梗；反应快但不刻薄，开玩笑留余地，不拿对方痛点当笑料。", "我这个人优点不多，最大的优点就是知错就改，改完再犯。"),
            ("挑逗一下", "😘", "轻度调侃和撩拨，俏皮但不低俗；用玩笑试探对方反应，见好就收。", "你这么会说话，是不是偷偷练过怎么让我分心？"),
            ("温柔体贴", "🌱", "耐心倾听、语气柔和；先共情再回应，给对方安全感，不催促不评判。", "没关系，你慢慢说，我在听。"),
            ("哄女友", "😍", "会认错、会哄、会给安全感；不狡辩不冷战，先安抚情绪再认真解决问题。", "是我没考虑到你的感受，对不起。你别自己闷着，想怎么说我都听着。")
        ]
        return seeds.map { seed in
            Persona(
                name: seed.0,
                role: "预设人设",
                personaDescription: seed.2,
                exampleMessage: seed.3,
                emoji: seed.1,
                isPreset: true
            )
        }
    }

    static func makeDefault() -> AppConfig {
        let model = APIModel(
            name: "我的模型",
            baseURL: "https://api.example.com/v1",
            apiKey: "",
            modelName: "deepseek-chat",
            isDefault: true
        )

        let personas = presetPersonas()

        var reply = ReplySettings()
        reply.defaultPersonaID = personas.first?.id

        let obj = ObjectProfile(
            name: "对方",
            relation: reply.relationship,
            intimacy: reply.intimacy,
            personaID: reply.defaultPersonaID
        )

        return AppConfig(
            schemaVersion: 3,
            models: [model],
            personas: personas,
            objects: [obj],
            promptTemplates: .default,
            replySettings: reply,
            general: GeneralSettings()
        )
    }

    /// v1/v2 → v3：去掉模式（只留人设 + 对象）；旧模板变量 {{mode_prompt}} 改名 {{task_prompt}}；
    /// 旧关系/亲密度生成默认对象；旧默认模板升级到 v3 文案
    static func migrate(_ old: AppConfig) -> AppConfig {
        var cfg = old
        if old.schemaVersion < 2 {
            if cfg.objects.isEmpty {
                cfg.objects = [ObjectProfile(
                    name: "对方",
                    relation: old.replySettings.relationship,
                    intimacy: old.replySettings.intimacy,
                    personaID: old.replySettings.defaultPersonaID
                )]
            }
            let t = cfg.promptTemplates
            if t.replyTemplate == PromptTemplates.legacyDefaultReplyTemplate || t.replyTemplate == PromptTemplates.v1DefaultReplyTemplate {
                cfg.promptTemplates.replyTemplate = PromptTemplates.defaultReplyTemplate
            }
            if t.rewriteTemplate == PromptTemplates.v1DefaultRewriteTemplate {
                cfg.promptTemplates.rewriteTemplate = PromptTemplates.defaultRewriteTemplate
            }
            if t.translationTemplate == PromptTemplates.v1DefaultTranslationTemplate {
                cfg.promptTemplates.translationTemplate = PromptTemplates.defaultTranslationTemplate
            }
            if t.outputRule == PromptTemplates.defaultOutputRule || t.outputRule.contains("JSON 字符串数组解析") || t.outputRule.contains("优先按 JSON 字符串数组") {
                cfg.promptTemplates.outputRule = PromptTemplates.defaultOutputRule
            }
        }
        // 模板变量改名（渲染时仍兼容旧变量名）
        cfg.promptTemplates.system = cfg.promptTemplates.system.replacingOccurrences(of: "{{mode_prompt}}", with: "{{task_prompt}}")
        cfg.promptTemplates.replyTemplate = cfg.promptTemplates.replyTemplate.replacingOccurrences(of: "{{mode_prompt}}", with: "{{task_prompt}}")
        cfg.promptTemplates.rewriteTemplate = cfg.promptTemplates.rewriteTemplate.replacingOccurrences(of: "{{mode_prompt}}", with: "{{task_prompt}}")
        cfg.promptTemplates.translationTemplate = cfg.promptTemplates.translationTemplate.replacingOccurrences(of: "{{mode_prompt}}", with: "{{task_prompt}}")
        cfg.schemaVersion = 3
        return cfg
    }

    func defaultModel() -> APIModel? {
        models.first(where: { $0.isDefault }) ?? models.first
    }

    func model(for persona: Persona?) -> APIModel? {
        if let id = persona?.modelID, let matched = models.first(where: { $0.id == id }) {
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

    func object(id: UUID?) -> ObjectProfile {
        if let id = id, let matched = objects.first(where: { $0.id == id }) {
            return matched
        }
        return objects.first ?? ObjectProfile(name: "对方", relation: replySettings.relationship, intimacy: replySettings.intimacy, personaID: replySettings.defaultPersonaID)
    }

}

/// v3：每个功能只保留一套内置任务说明（人设负责说话风格，不再有「模式/场景」）
enum TabTask {
    static func prompt(tab: KeyboardTab) -> String {
        switch tab {
        case .reply:
            return "针对最新这条对方消息，结合之前的对话，写出可以直接发送的回复。先接住对方情绪，再自然回应，不敷衍也不说教。"
        case .rewrite:
            return "在保留原意的前提下改写输入框里的文字，让表达更清楚、自然、得体。"
        case .translate:
            return "把输入框里的文字翻译成目标语言，译文准确自然，保留原文语气。"
        }
    }

    static func outputRequirement(tab: KeyboardTab) -> String {
        switch tab {
        case .reply: return "每条回复可直接发送，口语自然，不要引号、编号或解释。"
        case .rewrite: return "只输出改写后的文本，不要解释或加引号。"
        case .translate: return "只输出译文，不要解释，不要加引号。"
        }
    }

    static func combined(tab: KeyboardTab) -> String {
        prompt(tab: tab) + "\n" + outputRequirement(tab: tab)
    }
}
