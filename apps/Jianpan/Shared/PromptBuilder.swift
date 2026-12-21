import Foundation

struct ChatMessage: Codable, Equatable {
    let role: String
    let content: String
}

enum PromptBuilder {
    /// 当前生效的提示词包：JSON 导入过就用导入的，否则用内置默认（= v2.15 行为）
    static func activePack(_ config: AppConfig) -> PromptPack {
        config.promptPack ?? .builtin
    }

    private static func joinTask(_ task: String, _ requirement: String, fallback: String) -> String {
        let parts = [task, requirement]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if parts.isEmpty { return fallback }
        return parts.joined(separator: "\n")
    }

    static func buildMessages(
        tab: KeyboardTab,
        config: AppConfig,
        persona: Persona,
        object: ObjectProfile? = nil,
        input: String,
        contextMessages: [String],
        sourceLanguage: String = "自动检测",
        targetLanguage: String = "English",
        variation: Int = 0
    ) -> [ChatMessage] {
        let settings = config.replySettings
        let obj = object ?? config.object(id: nil)
        let pack = activePack(config)

        let taskPrompt: String
        switch tab {
        case .reply:
            taskPrompt = joinTask(pack.replyTask, pack.replyRequirement, fallback: TabTask.combined(tab: .reply))
        case .rewrite:
            taskPrompt = joinTask(pack.rewriteTask, pack.rewriteRequirement, fallback: TabTask.combined(tab: .rewrite))
        case .translate:
            taskPrompt = joinTask(pack.translateTask, pack.translateRequirement, fallback: TabTask.combined(tab: .translate))
        }

        let cleanInput = input.trimmingCharacters(in: .whitespacesAndNewlines)

        // 上下文去重、去空，并排除「最新这条」（它在模板里单独占 {{input}}）
        var seen: [String] = []
        for item in contextMessages {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != cleanInput, !seen.contains(trimmed) else { continue }
            seen.append(trimmed)
        }

        var personaText = "\(persona.name)：\(persona.personaDescription)"
        if !persona.role.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            personaText = "[\(persona.role)] " + personaText
        }
        let example = persona.exampleMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !example.isEmpty {
            let label = pack.personaExampleLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            if label.isEmpty {
                personaText += "（示例语气：\(example)）"
            } else {
                personaText += render(label, vars: ["example": example])
            }
        }

        var vars: [String: String] = [
            "persona": personaText,
            "object_name": obj.name.isEmpty ? "对方" : obj.name,
            "relationship": obj.relation,
            "intimacy": "\(Int((obj.intimacy * 100).rounded()))%",
            "task_prompt": taskPrompt,
            // 兼容旧自定义模板里的 {{mode_prompt}}
            "mode_prompt": taskPrompt,
            "input": input,
            "context": seen.joined(separator: "\n"),
            "length": lengthLabel(settings.length),
            "tone": toneLabel(settings.tone),
            "emoji": emojiLabel(settings.emojiCount),
            "source_language": sourceLanguage,
            "target_language": targetLanguage,
            "result_count": "\(max(1, settings.resultCount))"
        ]

        // 翻译可以用独立的翻译 system（JSON 里 translateSystem），不套「嘴替」和全局 system
        let baseSystem = render(config.promptTemplates.system, vars: vars)
        var systemText = baseSystem
        if tab == .translate {
            let translateSystem = pack.translateSystem.trimmingCharacters(in: .whitespacesAndNewlines)
            if !translateSystem.isEmpty {
                systemText = render(translateSystem, vars: vars)
            }
        }
        vars["system"] = systemText

        let template: String
        switch tab {
        case .rewrite: template = config.promptTemplates.rewriteTemplate
        case .reply: template = config.promptTemplates.replyTemplate
        case .translate: template = config.promptTemplates.translationTemplate
        }

        var userText = render(template, vars: vars)
        userText = userText.replacingOccurrences(of: "{{system}}", with: "")
        userText = userText.trimmingCharacters(in: .whitespacesAndNewlines)
        if userText.isEmpty {
            userText = input
        }

        if variation > 0 {
            let suffix = renderRound(pack.variationReply, round: variation)
            if suffix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                userText += "\n\n【换一批】第 \(variation) 轮：换表达、换切入点、换长度节奏，不要与上一轮重复。"
            } else {
                userText += "\n\n" + suffix
            }
        }
        if tab == .reply {
            let note = pack.multiMessageNote.trimmingCharacters(in: .whitespacesAndNewlines)
            if !note.isEmpty {
                userText += "\n\n" + note
            }
        }

        let includeInsight = (tab == .reply) && config.general.showInsight
        userText += "\n\n" + outputFormatRule(
            tab: tab,
            count: max(1, settings.resultCount),
            includeInsight: includeInsight,
            pack: pack
        )

        if systemText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [ChatMessage(role: "user", content: userText)]
        }
        return [
            ChatMessage(role: "system", content: systemText),
            ChatMessage(role: "user", content: userText)
        ]
    }

    /// 「读懂TA」：独立的分析请求，不套用人设回复逻辑、不生成人设话术。
    /// 只帮用户理解：这句话的潜在含义、对方的心理表达、对方想要什么，以及可参考的回复思路。
    static func buildInsightMessages(
        config: AppConfig,
        object: ObjectProfile? = nil,
        input: String,
        contextMessages: [String],
        variation: Int = 0
    ) -> [ChatMessage] {
        let obj = object ?? config.object(id: nil)
        let pack = activePack(config)
        let cleanInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen: [String] = []
        for item in contextMessages {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != cleanInput, !seen.contains(trimmed) else { continue }
            seen.append(trimmed)
        }

        let systemText = pack.analyzeSystem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? PromptPack.builtin.analyzeSystem
            : pack.analyzeSystem

        let relationship = obj.relation.isEmpty ? "朋友" : obj.relation
        let intimacy = "\(Int((obj.intimacy * 100).rounded()))%"
        let name = obj.name.isEmpty ? "对方" : obj.name
        let contextBlock = seen.isEmpty ? "（无）" : seen.joined(separator: "\n")

        let vars: [String: String] = [
            "name": name,
            "object_name": name,
            "relation": relationship,
            "relationship": relationship,
            "intimacy": intimacy,
            "context": contextBlock,
            "input": cleanInput
        ]

        let template = pack.analyzeUserTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? PromptPack.builtin.analyzeUserTemplate
            : pack.analyzeUserTemplate
        var userText = render(template, vars: vars)

        if variation > 0 {
            let suffix = renderRound(pack.variationAnalyze, round: variation)
            if suffix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                userText += "\n\n【重新分析】第 \(variation) 轮：换一个角度补充观察，不要重复上一轮的表达。"
            } else {
                userText += "\n\n" + suffix
            }
        }
        let output = pack.analyzeOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? PromptPack.builtin.analyzeOutput
            : pack.analyzeOutput
        userText += "\n\n" + render(output, vars: vars)

        return [
            ChatMessage(role: "system", content: systemText),
            ChatMessage(role: "user", content: userText)
        ]
    }

    static func insightOutputFormatRule() -> String {
        PromptPack.builtin.analyzeOutput
    }

    /// NDJSON 输出协议（支持 JSON 提示词包里的自定义格式）
    static func outputFormatRule(tab: KeyboardTab, count: Int, includeInsight: Bool, pack: PromptPack? = nil) -> String {
        let n = max(1, count)
        let active = pack ?? PromptPack.builtin
        let template: String
        switch tab {
        case .reply:
            template = includeInsight ? active.outputReplyWithInsight : active.outputReply
        case .rewrite:
            template = active.outputRewrite
        case .translate:
            template = active.outputTranslate
        }
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return renderCount(trimmed, count: n)
        }
        // 兜底：包字段为空时用内置规则
        let fallback: String
        switch tab {
        case .reply:
            fallback = includeInsight ? PromptPack.builtin.outputReplyWithInsight : PromptPack.builtin.outputReply
        case .rewrite:
            fallback = PromptPack.builtin.outputRewrite
        case .translate:
            fallback = PromptPack.builtin.outputTranslate
        }
        return renderCount(fallback, count: n)
    }

    private static func renderCount(_ text: String, count: Int) -> String {
        text
            .replacingOccurrences(of: "{{count}}", with: "\(count)")
            .replacingOccurrences(of: "{{result_count}}", with: "\(count)")
    }

    private static func renderRound(_ text: String, round: Int) -> String {
        text.replacingOccurrences(of: "{{round}}", with: "\(round)")
    }

    static func render(_ template: String, vars: [String: String]) -> String {
        var result = template
        for (key, value) in vars {
            result = result.replacingOccurrences(of: "{{\(key)}}", with: value)
        }
        return result
    }

    static func lengthLabel(_ value: Double) -> String {
        if value < 0.34 { return "短" }
        if value < 0.67 { return "中" }
        return "长"
    }

    static func toneLabel(_ value: Double) -> String {
        if value < 0.34 { return "轻声" }
        if value < 0.67 { return "适中" }
        return "强烈"
    }

    static func emojiLabel(_ value: Double) -> String {
        let count = Int((value * 3).rounded())
        return count <= 0 ? "0 个" : "约 \(count) 个"
    }
}
