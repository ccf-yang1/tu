import Foundation

/// v2.16：可整体导入 / 导出的提示词包。
/// 旧版 `PromptTemplates` 继续管 system 与三个拼装模板；本结构管其余会发给模型的文字：
/// 任务说明、输出格式、洞察分析、换一批 / 多条消息后缀、人设示例注入格式。
/// JSON 里只需写想改的字段（局部覆盖），没写的沿用当前值；省略的字段不会清空。
struct PromptPack: Codable, Equatable {
    /// 人设示例注入文案，占位符 {{example}}
    var personaExampleLabel: String
    /// 翻译请求的独立 system（为空则退回全局 system）
    var translateSystem: String
    var replyTask: String
    var replyRequirement: String
    var rewriteTask: String
    var rewriteRequirement: String
    var translateTask: String
    var translateRequirement: String
    /// 输出格式模板，占位符 {{count}}
    var outputReplyWithInsight: String
    var outputReply: String
    var outputRewrite: String
    var outputTranslate: String
    /// 「读懂TA」独立分析请求
    var analyzeSystem: String
    var analyzeUserTemplate: String
    var analyzeOutput: String
    /// 追加后缀，占位符 {{round}}
    var variationReply: String
    var variationAnalyze: String
    var multiMessageNote: String

    init(
        personaExampleLabel: String,
        translateSystem: String,
        replyTask: String,
        replyRequirement: String,
        rewriteTask: String,
        rewriteRequirement: String,
        translateTask: String,
        translateRequirement: String,
        outputReplyWithInsight: String,
        outputReply: String,
        outputRewrite: String,
        outputTranslate: String,
        analyzeSystem: String,
        analyzeUserTemplate: String,
        analyzeOutput: String,
        variationReply: String,
        variationAnalyze: String,
        multiMessageNote: String
    ) {
        self.personaExampleLabel = personaExampleLabel
        self.translateSystem = translateSystem
        self.replyTask = replyTask
        self.replyRequirement = replyRequirement
        self.rewriteTask = rewriteTask
        self.rewriteRequirement = rewriteRequirement
        self.translateTask = translateTask
        self.translateRequirement = translateRequirement
        self.outputReplyWithInsight = outputReplyWithInsight
        self.outputReply = outputReply
        self.outputRewrite = outputRewrite
        self.outputTranslate = outputTranslate
        self.analyzeSystem = analyzeSystem
        self.analyzeUserTemplate = analyzeUserTemplate
        self.analyzeOutput = analyzeOutput
        self.variationReply = variationReply
        self.variationAnalyze = variationAnalyze
        self.multiMessageNote = multiMessageNote
    }

    enum CodingKeys: String, CodingKey {
        case personaExampleLabel, translateSystem
        case replyTask, replyRequirement, rewriteTask, rewriteRequirement, translateTask, translateRequirement
        case outputReplyWithInsight, outputReply, outputRewrite, outputTranslate
        case analyzeSystem, analyzeUserTemplate, analyzeOutput
        case variationReply, variationAnalyze, multiMessageNote
    }

    /// 宽松解码：缺字段时按内置默认补齐，避免以后加字段导致整份配置解不出来
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let b = PromptPack.builtin
        personaExampleLabel = try c.decodeIfPresent(String.self, forKey: .personaExampleLabel) ?? b.personaExampleLabel
        translateSystem = try c.decodeIfPresent(String.self, forKey: .translateSystem) ?? b.translateSystem
        replyTask = try c.decodeIfPresent(String.self, forKey: .replyTask) ?? b.replyTask
        replyRequirement = try c.decodeIfPresent(String.self, forKey: .replyRequirement) ?? b.replyRequirement
        rewriteTask = try c.decodeIfPresent(String.self, forKey: .rewriteTask) ?? b.rewriteTask
        rewriteRequirement = try c.decodeIfPresent(String.self, forKey: .rewriteRequirement) ?? b.rewriteRequirement
        translateTask = try c.decodeIfPresent(String.self, forKey: .translateTask) ?? b.translateTask
        translateRequirement = try c.decodeIfPresent(String.self, forKey: .translateRequirement) ?? b.translateRequirement
        outputReplyWithInsight = try c.decodeIfPresent(String.self, forKey: .outputReplyWithInsight) ?? b.outputReplyWithInsight
        outputReply = try c.decodeIfPresent(String.self, forKey: .outputReply) ?? b.outputReply
        outputRewrite = try c.decodeIfPresent(String.self, forKey: .outputRewrite) ?? b.outputRewrite
        outputTranslate = try c.decodeIfPresent(String.self, forKey: .outputTranslate) ?? b.outputTranslate
        analyzeSystem = try c.decodeIfPresent(String.self, forKey: .analyzeSystem) ?? b.analyzeSystem
        analyzeUserTemplate = try c.decodeIfPresent(String.self, forKey: .analyzeUserTemplate) ?? b.analyzeUserTemplate
        analyzeOutput = try c.decodeIfPresent(String.self, forKey: .analyzeOutput) ?? b.analyzeOutput
        variationReply = try c.decodeIfPresent(String.self, forKey: .variationReply) ?? b.variationReply
        variationAnalyze = try c.decodeIfPresent(String.self, forKey: .variationAnalyze) ?? b.variationAnalyze
        multiMessageNote = try c.decodeIfPresent(String.self, forKey: .multiMessageNote) ?? b.multiMessageNote
    }

    /// 内置默认 = v2.15 的行为，未导入 JSON 时与旧版完全一致。
    static let builtin: PromptPack = {
        let analyzeSystem = """
        你是一个客观、敏锐的聊天分析师。你的任务不是替用户回复，也不是模仿任何人设说话，而是帮用户读懂对方消息背后的意思，让用户参考后自己决定怎么回复。
        只基于给出的消息分析，信息不足时明确写「不确定」，不要编造原文没有的事实，不要臆测对方身份；建议以把话说清楚、尊重对方、平等沟通为原则，不写操控、冷暴力、PUA 或套话。
        """

        let analyzeUser = """
        【对话对象】{{name}} · 关系 {{relation}} · 亲密度 {{intimacy}}
        【之前的对话】
        {{context}}
        【需要分析的对方消息】
        {{input}}

        如果【需要分析的对方消息】里包含多条带序号的消息（复制顺序可能从早到晚，也可能从晚到早），请先按对话逻辑判断哪条是对方最后发出的最新消息，重点分析这条最新消息，同时结合前面的消息理解上下文。
        请从以下四个角度给出分析，每个角度用 1-2 句具体说明，不要写空泛套话：
        1. 潜在含义：这句话表面说了什么、背后真正想表达什么；
        2. 对方心理：对方现在的情绪与心理状态、为什么这样说、在意什么；
        3. 对方想要：对方真正想要的回应、态度或行动是什么；
        4. 回复参考：给用户 1-2 句「可以往哪个方向接」的参考思路（给方向，不是替用户写好的固定话术）。
        """

        let analyzeOutput = """
        【输出格式（必须严格遵守）】
        只输出一行完整 JSON，不要换行，不要 [ ]，不要 ``` 代码块，不要任何解释或编号。
        JSON 结构固定为：{"t":"insight","emotion":"对方情绪，≤12字","meaning":"潜在含义，1-2句","psychology":"对方心理，1-2句","wants":"对方想要什么，1-2句","advice":"回复参考思路，1-2句，给方向不给固定话术"}
        """

        let header = """
        【输出格式（必须严格遵守）】
        只输出 NDJSON：每行一个完整 JSON 对象，行间不要逗号，不要 [ ]，不要 ``` 代码块，不要任何解释。
        """

        let insightLines = """
        第 1 行输出洞察：
        {"t":"insight","emotion":"情绪，≤10字","subtext":"潜台词，≤20字","advice":"建议，≤20字"}
        洞察只基于给出的消息判断，信息不足时写「不确定」，不要臆测身份/关系；建议以把话说清楚、尊重对方为原则，不写操控、冷暴力或 PUA 话术。
        """

        func tail(itemLabel: String) -> String {
            """
            接着输出 {{count}} 行 reply，每行一条独立的候选（必须正好 {{count}} 条，每条角度/措辞不同；禁止只输出 1 条，禁止把多条合并进同一个 text，禁止使用编号列表）：
            每一行的 JSON 结构固定为：{"t":"reply","text":"..."}（text 的值是\(itemLabel)的正文）
            即：第 1 行 reply 的 text 写第 1 条候选，第 2 行 reply 的 text 写第 2 条候选，依次输出到第 {{count}} 条，每条 \(itemLabel)单独成行。
            """
        }

        return PromptPack(
            personaExampleLabel: "（示例语气：{{example}}）",
            translateSystem: "",
            replyTask: "针对最新这条对方消息，结合之前的对话，写出可以直接发送的回复。先接住对方情绪，再自然回应，不敷衍也不说教。",
            replyRequirement: "每条回复可直接发送，口语自然，不要引号、编号或解释。",
            rewriteTask: "在保留原意的前提下改写输入框里的文字，让表达更清楚、自然、得体。",
            rewriteRequirement: "只输出改写后的文本，不要解释或加引号。",
            translateTask: "把输入框里的文字翻译成目标语言，译文准确自然，保留原文语气。",
            translateRequirement: "只输出译文，不要解释，不要加引号。",
            outputReplyWithInsight: [header, insightLines, tail(itemLabel: "可直接发送的回复")].joined(separator: "\n"),
            outputReply: [header, tail(itemLabel: "可直接发送的回复")].joined(separator: "\n"),
            outputRewrite: [header, tail(itemLabel: "可直接使用的改写结果")].joined(separator: "\n"),
            outputTranslate: [header, tail(itemLabel: "可直接使用的译文")].joined(separator: "\n"),
            analyzeSystem: analyzeSystem,
            analyzeUserTemplate: analyzeUser,
            analyzeOutput: analyzeOutput,
            variationReply: "【换一批】第 {{round}} 轮：换表达、换切入点、换长度节奏，不要与上一轮重复。",
            variationAnalyze: "【重新分析】第 {{round}} 轮：换一个角度补充观察，不要重复上一轮的表达。",
            multiMessageNote: "【多条消息说明】若【最新这条对方消息】里包含多条消息（通常带序号，复制顺序可能是从早到晚，也可能是从晚到早），请务必先根据对话逻辑判断哪一条是对方最后发出的最新消息，结合全部消息来回复这一条；不要只回复第一条，也不要忽略后面的消息。"
        )
    }()
}

// MARK: - 局部覆盖（JSON 只写想改的字段）

struct PromptPersonaPatch: Decodable {
    var name: String
    var personaDescription: String?
    var exampleMessage: String?
    var emoji: String?
}

struct PromptPackPatch: Decodable {
    var format: String?
    var version: Int?
    var name: String?
    var system: String?
    var replyTemplate: String?
    var rewriteTemplate: String?
    var translateTemplate: String?

    var personaExampleLabel: String?
    var translateSystem: String?
    var replyTask: String?
    var replyRequirement: String?
    var rewriteTask: String?
    var rewriteRequirement: String?
    var translateTask: String?
    var translateRequirement: String?
    var outputReplyWithInsight: String?
    var outputReply: String?
    var outputRewrite: String?
    var outputTranslate: String?
    var analyzeSystem: String?
    var analyzeUserTemplate: String?
    var analyzeOutput: String?
    var variationReply: String?
    var variationAnalyze: String?
    var multiMessageNote: String?

    var personas: [PromptPersonaPatch]?
}

struct PromptApplyResult {
    var updatedFields = 0
    var updatedPersonas: [String] = []
    var skippedPersonas: [String] = []
    var warnings: [String] = []

    var summary: String {
        var lines: [String] = []
        lines.append("已应用：\(updatedFields) 个提示词字段" + (updatedPersonas.isEmpty ? "" : "，\(updatedPersonas.count) 个人设"))
        if !updatedPersonas.isEmpty {
            lines.append("已更新人设：" + updatedPersonas.joined(separator: "、"))
        }
        if !skippedPersonas.isEmpty {
            lines.append("跳过（当前人设里没有同名项）：" + skippedPersonas.joined(separator: "、"))
        }
        for warning in warnings {
            lines.append("提醒：" + warning)
        }
        return lines.joined(separator: "\n")
    }
}

enum PromptPackError: LocalizedError {
    case emptyInput
    case invalidJSON(String)
    case notObject
    case unsupportedFormat(String)
    case unsupportedVersion(Int)
    case noKnownField
    case emptyField(String)
    case missingPlaceholder(field: String, placeholder: String)
    case badPersona(Int, String)

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "请先粘贴提示词 JSON。"
        case .invalidJSON(let detail):
            return "JSON 解析失败：\(detail)"
        case .notObject:
            return "最外层必须是一个 JSON 对象（以 { 开头）。"
        case .unsupportedFormat(let value):
            return "format 不支持：\(value)（应为 jianpan-prompts）。"
        case .unsupportedVersion(let value):
            return "version 不支持：\(value)（当前支持 1）。"
        case .noKnownField:
            return "没有识别到任何提示词字段（system / replyTemplate / replyTask / analyzeSystem / personas …）。"
        case .emptyField(let field):
            return "字段 \(field) 不能为空字符串。"
        case .missingPlaceholder(let field, let placeholder):
            return "字段 \(field) 缺少必需占位符 \(placeholder)。"
        case .badPersona(let index, let name):
            return "personas[\(index)]（\(name)）的 name 不能为空。"
        }
    }
}

extension PromptPack {
    // MARK: 字段与占位符表

    private static let packFields: [(label: String, keyPath: WritableKeyPath<PromptPack, String>, placeholders: Set<String>)] = [
        ("personaExampleLabel", \.personaExampleLabel, ["example"]),
        ("translateSystem", \.translateSystem, []),
        ("replyTask", \.replyTask, []),
        ("replyRequirement", \.replyRequirement, []),
        ("rewriteTask", \.rewriteTask, []),
        ("rewriteRequirement", \.rewriteRequirement, []),
        ("translateTask", \.translateTask, []),
        ("translateRequirement", \.translateRequirement, []),
        ("outputReplyWithInsight", \.outputReplyWithInsight, ["count"]),
        ("outputReply", \.outputReply, ["count"]),
        ("outputRewrite", \.outputRewrite, ["count"]),
        ("outputTranslate", \.outputTranslate, ["count"]),
        ("analyzeSystem", \.analyzeSystem, []),
        ("analyzeUserTemplate", \.analyzeUserTemplate, ["name", "object_name", "relation", "relationship", "intimacy", "context", "input"]),
        ("analyzeOutput", \.analyzeOutput, []),
        ("variationReply", \.variationReply, ["round"]),
        ("variationAnalyze", \.variationAnalyze, ["round"]),
        ("multiMessageNote", \.multiMessageNote, [])
    ]

    static let templatePlaceholders: Set<String> = [
        "system", "input", "context", "persona", "object_name", "relationship", "intimacy",
        "task_prompt", "mode_prompt", "length", "tone", "emoji",
        "source_language", "target_language", "result_count"
    ]

    private static func placeholdersUsed(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{([A-Za-z0-9_]+)\\}\\}") else { return [] }
        let ns = text as NSString
        var out: [String] = []
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if match.numberOfRanges > 1 {
                let name = ns.substring(with: match.range(at: 1))
                if !out.contains(name) { out.append(name) }
            }
        }
        return out
    }

    private static func validatePlaceholders(
        field: String,
        text: String,
        allowed: Set<String>,
        required: [String],
        warnings: inout [String]
    ) throws {
        let used = placeholdersUsed(in: text)
        for req in required where !used.contains(req) {
            throw PromptPackError.missingPlaceholder(field: field, placeholder: "{{\(req)}}")
        }
        let unknown = used.filter { !allowed.contains($0) }
        if !unknown.isEmpty {
            warnings.append("\(field) 里有未识别的变量：" + unknown.map { "{{\($0)}}" }.joined(separator: " "))
        }
    }

    // MARK: 应用 JSON

    @discardableResult
    static func applyJSON(_ rawText: String, to config: inout AppConfig) throws -> PromptApplyResult {
        let cleaned = stripCodeFence(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw PromptPackError.emptyInput }
        guard let data = cleaned.data(using: .utf8) else { throw PromptPackError.invalidJSON("不是 UTF-8 文本") }

        // 先确认最外层是对象，给比 DecodingError 更好懂的报错
        let obj: Any
        do {
            obj = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            throw PromptPackError.invalidJSON(error.localizedDescription)
        }
        guard let dict = obj as? [String: Any] else { throw PromptPackError.notObject }
        guard !dict.isEmpty else { throw PromptPackError.noKnownField }

        if let format = dict["format"] as? String {
            let normalized = format.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard normalized == "jianpan-prompts" else {
                throw PromptPackError.unsupportedFormat(format)
            }
        }
        if let version = dict["version"] as? Int, version > 1 {
            throw PromptPackError.unsupportedVersion(version)
        }

        let patch: PromptPackPatch
        do {
            patch = try JSONDecoder().decode(PromptPackPatch.self, from: data)
        } catch let decoding as DecodingError {
            throw PromptPackError.invalidJSON(describe(decoding))
        } catch {
            throw PromptPackError.invalidJSON(error.localizedDescription)
        }

        var result = PromptApplyResult()
        var pack = config.promptPack ?? .builtin
        var touched = false

        // 1) 旧的四个字段，直接写进 PromptTemplates（与旧编辑器保持同一份）
        func applyTemplate(_ value: String?, to keyPath: WritableKeyPath<PromptTemplates, String>, field: String, required: [String]) throws {
            guard let raw = value else { return }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw PromptPackError.emptyField(field) }
            try validatePlaceholders(
                field: field,
                text: text,
                allowed: PromptPack.templatePlaceholders,
                required: required,
                warnings: &result.warnings
            )
            config.promptTemplates[keyPath: keyPath] = text
            result.updatedFields += 1
        }

        try applyTemplate(patch.system, to: \.system, field: "system", required: [])
        try applyTemplate(patch.replyTemplate, to: \.replyTemplate, field: "replyTemplate", required: ["input"])
        try applyTemplate(patch.rewriteTemplate, to: \.rewriteTemplate, field: "rewriteTemplate", required: ["input"])
        try applyTemplate(patch.translateTemplate, to: \.translationTemplate, field: "translateTemplate", required: ["input"])

        // 2) 其余高级字段，写进 PromptPack
        let patchValues: [String: String?] = [
            "personaExampleLabel": patch.personaExampleLabel,
            "translateSystem": patch.translateSystem,
            "replyTask": patch.replyTask,
            "replyRequirement": patch.replyRequirement,
            "rewriteTask": patch.rewriteTask,
            "rewriteRequirement": patch.rewriteRequirement,
            "translateTask": patch.translateTask,
            "translateRequirement": patch.translateRequirement,
            "outputReplyWithInsight": patch.outputReplyWithInsight,
            "outputReply": patch.outputReply,
            "outputRewrite": patch.outputRewrite,
            "outputTranslate": patch.outputTranslate,
            "analyzeSystem": patch.analyzeSystem,
            "analyzeUserTemplate": patch.analyzeUserTemplate,
            "analyzeOutput": patch.analyzeOutput,
            "variationReply": patch.variationReply,
            "variationAnalyze": patch.variationAnalyze,
            "multiMessageNote": patch.multiMessageNote
        ]

        for field in packFields {
            guard let value = patchValues[field.label] ?? nil else { continue }
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw PromptPackError.emptyField(field.label) }
            let required: [String]
            if field.label == "analyzeUserTemplate" {
                required = ["input"]
            } else if field.label.hasPrefix("output") {
                required = ["count"]
            } else {
                required = []
            }
            try validatePlaceholders(
                field: field.label,
                text: text,
                allowed: field.placeholders,
                required: required,
                warnings: &result.warnings
            )
            pack[keyPath: field.keyPath] = text
            result.updatedFields += 1
            touched = true
        }

        if touched {
            config.promptPack = pack
        }

        // 3) 人设：按 name 匹配已有项，只更新描述 / 示例 / emoji
        if let personaPatches = patch.personas {
            for (index, item) in personaPatches.enumerated() {
                let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { throw PromptPackError.badPersona(index, "空名称") }
                guard let personaIndex = config.personas.firstIndex(where: { $0.name == name }) else {
                    if !result.skippedPersonas.contains(name) { result.skippedPersonas.append(name) }
                    continue
                }
                var changed = false
                if let desc = item.personaDescription {
                    let text = desc.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { throw PromptPackError.emptyField("personas[\(index)].personaDescription") }
                    config.personas[personaIndex].personaDescription = text
                    changed = true
                }
                if let example = item.exampleMessage {
                    config.personas[personaIndex].exampleMessage = example.trimmingCharacters(in: .whitespacesAndNewlines)
                    changed = true
                }
                if let emoji = item.emoji {
                    let text = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        config.personas[personaIndex].emoji = text
                        changed = true
                    }
                }
                if changed {
                    result.updatedPersonas.append(name)
                    result.updatedFields += 1
                }
            }
        }

        guard result.updatedFields > 0 else { throw PromptPackError.noKnownField }
        return result
    }

    // MARK: 导出当前配置为 JSON

    private struct ExportPersona: Encodable {
        var name: String
        var personaDescription: String
        var exampleMessage: String
        var emoji: String
    }

    private struct ExportPack: Encodable {
        var format: String = "jianpan-prompts"
        var version: Int = 1
        var system: String
        var replyTemplate: String
        var rewriteTemplate: String
        var translateTemplate: String
        var personaExampleLabel: String
        var translateSystem: String
        var replyTask: String
        var replyRequirement: String
        var rewriteTask: String
        var rewriteRequirement: String
        var translateTask: String
        var translateRequirement: String
        var outputReplyWithInsight: String
        var outputReply: String
        var outputRewrite: String
        var outputTranslate: String
        var analyzeSystem: String
        var analyzeUserTemplate: String
        var analyzeOutput: String
        var variationReply: String
        var variationAnalyze: String
        var multiMessageNote: String
        var personas: [ExportPersona]
    }

    static func exportJSON(config: AppConfig) -> String {
        let pack = config.promptPack ?? .builtin
        let export = ExportPack(
            system: config.promptTemplates.system,
            replyTemplate: config.promptTemplates.replyTemplate,
            rewriteTemplate: config.promptTemplates.rewriteTemplate,
            translateTemplate: config.promptTemplates.translationTemplate,
            personaExampleLabel: pack.personaExampleLabel,
            translateSystem: pack.translateSystem,
            replyTask: pack.replyTask,
            replyRequirement: pack.replyRequirement,
            rewriteTask: pack.rewriteTask,
            rewriteRequirement: pack.rewriteRequirement,
            translateTask: pack.translateTask,
            translateRequirement: pack.translateRequirement,
            outputReplyWithInsight: pack.outputReplyWithInsight,
            outputReply: pack.outputReply,
            outputRewrite: pack.outputRewrite,
            outputTranslate: pack.outputTranslate,
            analyzeSystem: pack.analyzeSystem,
            analyzeUserTemplate: pack.analyzeUserTemplate,
            analyzeOutput: pack.analyzeOutput,
            variationReply: pack.variationReply,
            variationAnalyze: pack.variationAnalyze,
            multiMessageNote: pack.multiMessageNote,
            personas: config.personas.map {
                ExportPersona(
                    name: $0.name,
                    personaDescription: $0.personaDescription,
                    exampleMessage: $0.exampleMessage,
                    emoji: $0.emoji
                )
            }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(export), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    /// 兼容用户从 Markdown 代码块里复制（```json ... ```）
    static func stripCodeFence(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            if let firstLineEnd = s.firstIndex(of: "\n") {
                s = String(s[s.index(after: firstLineEnd)...])
            }
        }
        if s.hasSuffix("```") {
            s = String(s.dropLast(3))
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .typeMismatch(_, let ctx):
            let path = ctx.codingPath.map { $0.stringValue }.joined(separator: ".")
            return "字段 \(path.isEmpty ? "(根)" : path) 类型不对（\(ctx.debugDescription)）"
        case .valueNotFound(_, let ctx):
            let path = ctx.codingPath.map { $0.stringValue }.joined(separator: ".")
            return "字段 \(path) 值缺失"
        case .keyNotFound(let key, let ctx):
            let path = ctx.codingPath.map { $0.stringValue }.joined(separator: ".")
            return "缺少字段 \(path.isEmpty ? key.stringValue : path + "." + key.stringValue)"
        case .dataCorrupted(let ctx):
            return ctx.debugDescription
        @unknown default:
            return "未知解析错误"
        }
    }
}
