import Foundation

struct ChatMessage: Codable, Equatable {
    let role: String
    let content: String
}

enum PromptBuilder {
    static func buildMessages(
        tab: KeyboardTab,
        config: AppConfig,
        persona: Persona,
        mode: ModeConfig,
        object: ObjectProfile? = nil,
        input: String,
        contextMessages: [String],
        sourceLanguage: String = "自动检测",
        targetLanguage: String = "English",
        variation: Int = 0
    ) -> [ChatMessage] {
        let settings = config.replySettings
        let obj = object ?? config.object(id: nil)

        let modePrompt = [mode.prompt, mode.outputRequirement]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n")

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
        if !persona.exampleMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            personaText += "（示例语气：\(persona.exampleMessage)）"
        }

        var vars: [String: String] = [
            "persona": personaText,
            "object_name": obj.name.isEmpty ? "对方" : obj.name,
            "relationship": obj.relation,
            "intimacy": "\(Int((obj.intimacy * 100).rounded()))%",
            "mode_prompt": modePrompt,
            "input": input,
            "context": seen.joined(separator: "\n"),
            "length": lengthLabel(settings.length),
            "tone": toneLabel(settings.tone),
            "emoji": emojiLabel(settings.emojiCount),
            "source_language": sourceLanguage,
            "target_language": targetLanguage,
            "result_count": "\(max(1, settings.resultCount))"
        ]

        let systemTemplate = config.promptTemplates.system
        let systemText = render(systemTemplate, vars: vars)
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
            userText += "\n\n【换一批】第 \(variation) 轮：换表达、换切入点、换长度节奏，不要与上一轮重复。"
        }

        let includeInsight = (tab == .reply) && config.general.showInsight
        userText += "\n\n" + outputFormatRule(tab: tab, count: max(1, settings.resultCount), includeInsight: includeInsight)

        if systemText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [ChatMessage(role: "user", content: userText)]
        }
        return [
            ChatMessage(role: "system", content: systemText),
            ChatMessage(role: "user", content: userText)
        ]
    }

    /// NDJSON 输出协议（§5.2）
    static func outputFormatRule(tab: KeyboardTab, count: Int, includeInsight: Bool) -> String {
        var lines: [String] = []
        lines.append("【输出格式（必须严格遵守）】")
        lines.append("只输出 NDJSON：每行一个完整 JSON 对象，行间不要逗号，不要 [ ]，不要 ``` 代码块，不要任何解释。")
        if includeInsight {
            lines.append("第 1 行：")
            lines.append("{\"t\":\"insight\",\"emotion\":\"情绪，≤10字\",\"subtext\":\"潜台词，≤20字\",\"advice\":\"建议，≤20字\"}")
            lines.append("洞察只基于给出的消息判断，信息不足时写「不确定」，不要臆测身份/关系；建议以把话说清楚、尊重对方为原则，不写操控、冷暴力或 PUA 话术。")
        }
        let itemLabel = tab == .reply ? "一条可直接发送的回复" : (tab == .translate ? "一条可直接使用的译文" : "一条可直接使用的改写结果")
        lines.append("其后 \(count) 行：")
        lines.append("{\"t\":\"reply\",\"text\":\"\(itemLabel)\"}")
        return lines.joined(separator: "\n")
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
