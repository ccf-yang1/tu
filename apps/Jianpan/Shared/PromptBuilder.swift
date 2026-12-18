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
        input: String,
        contextMessages: [String],
        sourceLanguage: String = "中文",
        targetLanguage: String = "English"
    ) -> [ChatMessage] {
        let settings = config.replySettings
        let modePrompt = [mode.prompt, mode.outputRequirement]
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: "\n")

        var vars: [String: String] = [
            "persona": "\(persona.name)：\(persona.personaDescription)",
            "relationship": settings.relationship,
            "intimacy": "\(Int((settings.intimacy * 100).rounded()))%",
            "mode_prompt": modePrompt,
            "input": input,
            "context": contextMessages.joined(separator: "\n"),
            "length": lengthLabel(settings.length),
            "tone": toneLabel(settings.tone),
            "emoji": emojiLabel(settings.emojiCount),
            "source_language": sourceLanguage,
            "target_language": targetLanguage,
            "result_count": "\(settings.resultCount)"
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

        if systemText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [ChatMessage(role: "user", content: userText)]
        }
        return [
            ChatMessage(role: "system", content: systemText),
            ChatMessage(role: "user", content: userText)
        ]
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
