import Foundation

enum ParsedResponse: Equatable {
    case list([String])
    case plain(String)
}

enum ResponseParseError: LocalizedError {
    case empty

    var errorDescription: String? {
        switch self {
        case .empty: return "模型返回为空，请重试或调整提示语模板"
        }
    }
}

enum ResponseParser {
    private static let thinkPattern = "<think(?:ing)?>[\\s\\S]*?</think(?:ing)?>"
    private static let orphanThinkClose = "</think(?:ing)?>"

    static func stripThinking(_ text: String) -> String {
        var result = text
        if let regex = try? NSRegularExpression(pattern: thinkPattern, options: [.caseInsensitive]) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
        }
        if let regex = try? NSRegularExpression(pattern: orphanThinkClose, options: [.caseInsensitive]) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "")
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripCodeFence(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            if let firstNewline = s.firstIndex(of: "\n") {
                s = String(s[s.index(after: firstNewline)...])
            }
            if s.hasSuffix("```") {
                s.removeLast(3)
            }
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    static func parse(content: String, expectedCount: Int, filterThinking: Bool = true) throws -> ParsedResponse {
        var cleaned = filterThinking ? stripThinking(content) : content.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned = stripCodeFence(cleaned)

        if let items = tryParseArray(cleaned), !items.isEmpty {
            let limited = Array(items.prefix(max(1, expectedCount)))
            return .list(limited)
        }

        // 兜底：去掉可能的解释文字，只尝试最外层 [] 片段
        if let start = cleaned.firstIndex(of: "["), let end = cleaned.lastIndex(of: "]"), start < end {
            let candidate = String(cleaned[start...end])
            if let items = tryParseArray(candidate), !items.isEmpty {
                let limited = Array(items.prefix(max(1, expectedCount)))
                return .list(limited)
            }
        }

        if cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw ResponseParseError.empty
        }
        return .plain(cleaned)
    }

    private static func tryParseArray(_ text: String) -> [String]? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data, options: [.allowFragments]) else {
            return nil
        }
        if let arr = json as? [Any] {
            let strings = arr.compactMap(extractString)
            return strings.isEmpty ? nil : strings
        }
        if let dict = json as? [String: Any],
           let arr = (dict["results"] ?? dict["data"] ?? dict["items"]) as? [Any] {
            let strings = arr.compactMap(extractString)
            return strings.isEmpty ? nil : strings
        }
        return nil
    }

    private static func extractString(_ value: Any) -> String? {
        if let s = value as? String {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let dict = value as? [String: Any] {
            for key in ["text", "content", "result"] {
                if let s = dict[key] as? String {
                    let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { return trimmed }
                }
            }
        }
        return nil
    }
}
