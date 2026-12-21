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
        object: ObjectProfile? = nil,
        input: String,
        contextMessages: [String],
        sourceLanguage: String = "自动检测",
        targetLanguage: String = "English",
        variation: Int = 0
    ) -> [ChatMessage] {
        let settings = config.replySettings
        let obj = object ?? config.object(id: nil)

        let taskPrompt = TabTask.combined(tab: tab)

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
        if tab == .reply {
            userText += "\n\n【多条消息说明】若【最新这条对方消息】里包含多条消息（通常带序号，复制顺序可能是从早到晚，也可能是从晚到早），请务必先根据对话逻辑判断哪一条是对方最后发出的最新消息，结合全部消息来回复这一条；不要只回复第一条，也不要忽略后面的消息。"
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
        let n = max(1, count)
        var lines: [String] = []
        lines.append("【输出格式（必须严格遵守）】")
        lines.append("只输出 NDJSON：每行一个完整 JSON 对象，行间不要逗号，不要 [ ]，不要 ``` 代码块，不要任何解释。")
        if includeInsight {
            lines.append("第 1 行输出洞察：")
            lines.append("{\"t\":\"insight\",\"emotion\":\"情绪，≤10字\",\"subtext\":\"潜台词，≤20字\",\"advice\":\"建议，≤20字\"}")
            lines.append("洞察只基于给出的消息判断，信息不足时写「不确定」，不要臆测身份/关系；建议以把话说清楚、尊重对方为原则，不写操控、冷暴力或 PUA 话术。")
        }
        let itemLabel = tab == .reply ? "可直接发送的回复" : (tab == .translate ? "可直接使用的译文" : "可直接使用的改写结果")
        lines.append("接着输出 \(n) 行 reply，每行一条独立的候选（必须正好 \(n) 条，每条角度/措辞不同；禁止只输出 1 条，禁止把多条合并进同一个 text，禁止使用编号列表）：")
        lines.append("每一行的 JSON 结构固定为：{\"t\":\"reply\",\"text\":\"...\"}（text 的值是\(itemLabel)的正文）")
        lines.append("即：第 1 行 reply 的 text 写第 1 条候选，第 2 行 reply 的 text 写第 2 条候选，依次输出到第 \(n) 条，每条 \(itemLabel)单独成行。")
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
