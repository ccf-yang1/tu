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

/// v2：模式归属的功能域（修掉「改写模式挂在帮我回下」的语义错配）
enum ModeScope: String, Codable, CaseIterable, Identifiable {
    case reply
    case rewrite
    case translate

    var id: String { rawValue }

    var tab: KeyboardTab {
        switch self {
        case .reply: return .reply
        case .rewrite: return .rewrite
        case .translate: return .translate
        }
    }

    var title: String { tab.title }

    init(tab: KeyboardTab) {
        switch tab {
        case .reply: self = .reply
        case .rewrite: self = .rewrite
        case .translate: self = .translate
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
    var outputRequirement: String = ""
    var colorHex: String = "#5B5CF0"
    var isEnabled: Bool = true
    var modelID: UUID? = nil
    var scope: ModeScope = .rewrite

    enum CodingKeys: String, CodingKey {
        case id, name, prompt, outputRequirement, colorHex, isEnabled, modelID, scope
    }

    init(
        id: UUID = UUID(),
        name: String,
        prompt: String,
        outputRequirement: String = "",
        colorHex: String = "#5B5CF0",
        isEnabled: Bool = true,
        modelID: UUID? = nil,
        scope: ModeScope = .rewrite
    ) {
        self.id = id
        self.name = name
        self.prompt = prompt
        self.outputRequirement = outputRequirement
        self.colorHex = colorHex
        self.isEnabled = isEnabled
        self.modelID = modelID
        self.scope = scope
    }

    /// v1 配置没有 scope 字段：缺省归入「帮我改」，由迁移逻辑改写
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "未命名"
        prompt = try c.decodeIfPresent(String.self, forKey: .prompt) ?? ""
        outputRequirement = try c.decodeIfPresent(String.self, forKey: .outputRequirement) ?? ""
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#5B5CF0"
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        modelID = try c.decodeIfPresent(UUID.self, forKey: .modelID)
        scope = try c.decodeIfPresent(ModeScope.self, forKey: .scope) ?? .rewrite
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

/// v2：帮我回的洞察（对应 IPA 的 psychological_analysis / strategy）
struct AnalysisInsight: Codable, Equatable {
    var emotion: String = ""
    var subtext: String = ""
    var advice: String = ""

    var isEmpty: Bool {
        emotion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && subtext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && advice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
    【任务】{{mode_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【原文】
    {{input}}
    """

    static let defaultReplyTemplate = """
    {{system}}

    【我的人设】{{persona}}
    【对方】{{object_name}} · 关系 {{relationship}} · 亲密度 {{intimacy}}
    【回复场景】{{mode_prompt}}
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
    【任务】{{mode_prompt}}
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
    【任务】{{mode_prompt}}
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
    【任务】{{mode_prompt}}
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
    【任务】{{mode_prompt}}
    【长度】{{length}} · 语气 {{tone}} · Emoji {{emoji}}
    【上下文】{{context}}
    【原文】
    {{input}}

    输出 {{result_count}} 条结果，JSON 字符串数组，只输出 JSON。
    """

    static let v1DefaultTranslationTemplate = """
    {{system}}

    【人设】{{persona}}
    【任务】{{mode_prompt}}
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
    var schemaVersion: Int = 2
    var models: [APIModel]
    var modes: [ModeConfig]
    var personas: [Persona]
    var objects: [ObjectProfile] = []
    var promptTemplates: PromptTemplates
    var replySettings: ReplySettings
    var general: GeneralSettings

    static let relationships = ["陌生人", "朋友", "熟悉", "恋人", "职场"]
    static let translateTargets = ["English", "日本語", "한국어", "繁體中文", "中文"]

    enum CodingKeys: String, CodingKey {
        case schemaVersion, models, modes, personas, objects, promptTemplates, replySettings, general
    }

    init(
        schemaVersion: Int = 2,
        models: [APIModel],
        modes: [ModeConfig],
        personas: [Persona],
        objects: [ObjectProfile] = [],
        promptTemplates: PromptTemplates,
        replySettings: ReplySettings,
        general: GeneralSettings
    ) {
        self.schemaVersion = schemaVersion
        self.models = models
        self.modes = modes
        self.personas = personas
        self.objects = objects
        self.promptTemplates = promptTemplates
        self.replySettings = replySettings
        self.general = general
    }

    /// v1 配置没有 schemaVersion / objects：宽松解码，缺省按 v1 处理
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        models = try c.decodeIfPresent([APIModel].self, forKey: .models) ?? []
        modes = try c.decodeIfPresent([ModeConfig].self, forKey: .modes) ?? []
        personas = try c.decodeIfPresent([Persona].self, forKey: .personas) ?? []
        objects = try c.decodeIfPresent([ObjectProfile].self, forKey: .objects) ?? []
        promptTemplates = try c.decodeIfPresent(PromptTemplates.self, forKey: .promptTemplates) ?? .default
        replySettings = try c.decodeIfPresent(ReplySettings.self, forKey: .replySettings) ?? ReplySettings()
        general = try c.decodeIfPresent(GeneralSettings.self, forKey: .general) ?? GeneralSettings()
    }

    static func makeDefault() -> AppConfig {
        let model = APIModel(
            name: "我的模型",
            baseURL: "https://api.example.com/v1",
            apiKey: "",
            modelName: "deepseek-chat",
            isDefault: true
        )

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

        let obj = ObjectProfile(
            name: "对方",
            relation: reply.relationship,
            intimacy: reply.intimacy,
            personaID: reply.defaultPersonaID
        )

        return AppConfig(
            schemaVersion: 2,
            models: [model],
            modes: ModeDefaults.replyModes + ModeDefaults.rewriteModes + ModeDefaults.translateModes,
            personas: personas,
            objects: [obj],
            promptTemplates: .default,
            replySettings: reply,
            general: GeneralSettings()
        )
    }

    /// v1 → v2：旧模式归入「帮我改」，补 reply / translate 场景芯片，旧关系/亲密度生成默认对象「对方」
    static func migrate(fromV1 old: AppConfig) -> AppConfig {
        var cfg = old
        cfg.schemaVersion = 2
        cfg.modes = cfg.modes.map { m in
            var copy = m
            copy.scope = .rewrite
            return copy
        }
        cfg.modes += ModeDefaults.replyModes + ModeDefaults.translateModes

        if cfg.objects.isEmpty {
            cfg.objects = [ObjectProfile(
                name: "对方",
                relation: old.replySettings.relationship,
                intimacy: old.replySettings.intimacy,
                personaID: old.replySettings.defaultPersonaID
            )]
        }

        // 旧默认模板升级到 v2 文案；用户自己改过的模板保持不动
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
        return cfg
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

    func object(id: UUID?) -> ObjectProfile {
        if let id = id, let matched = objects.first(where: { $0.id == id }) {
            return matched
        }
        return objects.first ?? ObjectProfile(name: "对方", relation: replySettings.relationship, intimacy: replySettings.intimacy, personaID: replySettings.defaultPersonaID)
    }

    /// 按功能域取场景芯片
    func enabledModes(scope: ModeScope) -> [ModeConfig] {
        modes.filter { $0.isEnabled && $0.scope == scope }
    }

    /// 兼容旧调用：全部已启用模式
    func enabledModes() -> [ModeConfig] {
        modes.filter { $0.isEnabled }
    }
}

/// v2 预设场景（芯片）
enum ModeDefaults {
    static var replyModes: [ModeConfig] {
        [
            ModeConfig(name: "高情商", prompt: "先接住对方的情绪，再给出回应；体贴、会接话，不敷衍也不说教。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#5B5CF0", scope: .reply),
            ModeConfig(name: "真诚", prompt: "直接、坦率地表达真实想法，不绕弯子也不套路，但不生硬。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#30B15B", scope: .reply),
            ModeConfig(name: "幽默", prompt: "用轻松诙谐的方式接话，可以适度玩梗、自嘲，但不冒犯、不油腻。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#E08A1E", scope: .reply),
            ModeConfig(name: "简短", prompt: "用 1 句话、20 字以内说清重点，不展开。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#8A7CFF", scope: .reply),
            ModeConfig(name: "松弛", prompt: "语气放松随意，像和熟人日常聊天，可以用口语和语气词，不必太完整。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#2AA9A0", scope: .reply),
            ModeConfig(name: "暧昧", prompt: "保持若有若无的暧昧感，留一点想象空间，不过界、不低俗。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#D65DB1", scope: .reply),
            ModeConfig(name: "邀约", prompt: "自然地把话题引向见面或一起做某件事，给出具体的时间和理由，不给对方压力。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#E5484D", scope: .reply),
            ModeConfig(name: "安慰", prompt: "先共情对方的情绪，再给陪伴或实际支持，不说教、不灌鸡汤。", outputRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。", colorHex: "#4E7CF6", scope: .reply)
        ]
    }

    static var rewriteModes: [ModeConfig] {
        [
            ModeConfig(name: "逻辑", prompt: "重新组织句子顺序，理顺因果和转折，保留原意，不添加原文没有的信息。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#5B5CF0", scope: .rewrite),
            ModeConfig(name: "流畅", prompt: "改掉拗口、重复、口语赘余，让表达顺滑自然，保留原意。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#30B15B", scope: .rewrite),
            ModeConfig(name: "格式", prompt: "整理分段、标点、列表，让消息清晰易读，保留原意。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#E08A1E", scope: .rewrite),
            ModeConfig(name: "简短礼貌", prompt: "压缩到 1~2 句，语气礼貌克制，保留核心意思。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#8A7CFF", scope: .rewrite),
            ModeConfig(name: "更自然", prompt: "改掉书面腔和翻译腔，让它像真人随口说出来的话，保留原意。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#3B9EFF", scope: .rewrite),
            ModeConfig(name: "更短", prompt: "压缩到原意不变的最短表达，删掉重复和铺垫。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#2AA9A0", scope: .rewrite),
            ModeConfig(name: "更礼貌", prompt: "在保留原意的前提下，让措辞更客气、体面、留有余地。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#D65DB1", scope: .rewrite),
            ModeConfig(name: "更正式", prompt: "改成正式、得体的书面表达，用词准确、结构完整。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#7A5AF8", scope: .rewrite),
            ModeConfig(name: "更有条理", prompt: "把要点分条或分段讲清楚，层次分明，保留原意。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#E5484D", scope: .rewrite),
            ModeConfig(name: "更撩", prompt: "让语气更有心动感和调侃感，但不轻浮、不越界。", outputRequirement: "只输出改写后的文本，不要解释或加引号。", colorHex: "#F25F9C", scope: .rewrite)
        ]
    }

    static var translateModes: [ModeConfig] {
        [
            ModeConfig(name: "直译", prompt: "忠实原文逐句翻译，不增删信息，不改写语气。", outputRequirement: "只输出译文，不要解释，不要加引号。", colorHex: "#5B5CF0", scope: .translate),
            ModeConfig(name: "自然口语", prompt: "译成目标语言母语者日常会说的表达，通顺自然，不逐字硬译。", outputRequirement: "只输出译文，不要解释，不要加引号。", colorHex: "#30B15B", scope: .translate),
            ModeConfig(name: "保留语气", prompt: "保留原文的语气、情绪强度和口癖，让译文听起来还是同一个人说的。", outputRequirement: "只输出译文，不要解释，不要加引号。", colorHex: "#E08A1E", scope: .translate)
        ]
    }
}
