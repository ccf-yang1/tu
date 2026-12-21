import Foundation

enum NDJSONEvent: Equatable {
    case insight(AnalysisInsight)
    case reply(String)
}

/// 流式输出协议：每行一个完整 JSON 对象（NDJSON / JSON Lines）。
/// 收到一行就能立刻渲染一张卡；一个事件都解析不出来时，结束处回落到旧的 ResponseParser。
final class NDJSONParser {
    private var buffer = ""
    private(set) var raw = ""

    var rawContent: String { raw }

    /// 流式：每来一个 token 调用一次，按行切出已完成的对象
    func feed(_ token: String) -> [NDJSONEvent] {
        buffer += token
        raw += token
        var out: [NDJSONEvent] = []
        while let nl = buffer.firstIndex(of: "\n") {
            let line = String(buffer[..<nl]).trimmingCharacters(in: .whitespaces)
            buffer = String(buffer[buffer.index(after: nl)...])
            if let ev = Self.decode(line) {
                out.append(ev)
            }
        }
        return out
    }

    /// 结束：flush 尾部；如果一个事件都没有，交给旧的 ResponseParser 兜底（整段 JSON / 纯文本）
    func finish(expectedCount: Int = 6) -> (events: [NDJSONEvent], fallback: ParsedResponse?) {
        var out: [NDJSONEvent] = []
        let tail = buffer.trimmingCharacters(in: .whitespaces)
        buffer = ""
        if let ev = Self.decode(tail) {
            out.append(ev)
        }
        if out.isEmpty {
            let cleaned = ResponseParser.stripCodeFence(ResponseParser.stripThinking(raw))
            if let parsed = try? ResponseParser.parse(content: cleaned, expectedCount: expectedCount, filterThinking: false) {
                return ([], parsed)
            }
        }
        return (out, nil)
    }

    /// 非流式整包文本（例如端点不支持 stream）按同一协议解析
    static func parseAll(_ content: String, expectedCount: Int = 6) -> (events: [NDJSONEvent], fallback: ParsedResponse?) {
        let parser = NDJSONParser()
        let fed = parser.feed(content)
        let tail = parser.finish(expectedCount: expectedCount)
        return (fed + tail.events, tail.fallback)
    }

    static func result(from events: [NDJSONEvent]) -> ReplyResult {
        var insight: AnalysisInsight?
        var replies: [String] = []
        for event in events {
            switch event {
            case .insight(let item):
                if !item.isEmpty { insight = item }
            case .reply(let text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && !replies.contains(trimmed) {
                    replies.append(trimmed)
                }
            }
        }
        return ReplyResult(insight: insight, replies: replies)
    }

    private static func decode(_ line: String) -> NDJSONEvent? {
        let s = line.trimmingCharacters(in: .whitespaces)
        guard s.hasPrefix("{"), let data = s.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        let kind = (obj["t"] as? String) ?? (obj["type"] as? String)
        switch kind {
        case "insight":
            func str(_ keys: [String]) -> String {
                for key in keys {
                    if let value = (obj[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                        return value
                    }
                }
                return ""
            }
            let meaning = str(["meaning", "potentialMeaning", "潜在含义"])
            let subtext = str(["subtext", "潜台词"])
            let item = AnalysisInsight(
                emotion: str(["emotion", "情绪"]),
                subtext: subtext.isEmpty ? meaning : subtext,
                advice: str(["advice", "回复参考", "建议"]),
                meaning: meaning.isEmpty ? subtext : meaning,
                psychology: str(["psychology", "mind", "心理", "对方心理"]),
                wants: str(["wants", "want", "对方想要", "诉求"])
            )
            return item.isEmpty ? nil : .insight(item)
        case "reply":
            guard let t = (obj["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else {
                return nil
            }
            return .reply(t)
        default:
            return nil
        }
    }

    /// 把多条回复规整成独立卡片：
    /// - 去掉模型自带的行首编号（1. / 1、/ - 等）
    /// - 只返回了 1 条但模型在 text 里用换行分了好几条时，按行拆开
    /// - 去重、去空
    static func normalizeReplies(_ rawReplies: [String], expectedCount: Int) -> [String] {
        var out: [String] = []
        func appendUnique(_ text: String) {
            let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty, !out.contains(cleaned) else { return }
            out.append(cleaned)
        }
        let wantMore = expectedCount > 1
        for raw in rawReplies {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if wantMore, rawReplies.count < expectedCount {
                let lines = trimmed.components(separatedBy: .newlines)
                    .map { stripListPrefix($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    .filter { !$0.isEmpty }
                if lines.count > 1, lines.count <= max(expectedCount, 6) {
                    for line in lines { appendUnique(line) }
                    continue
                }
            }
            appendUnique(stripListPrefix(trimmed))
        }
        return out
    }

    /// 去掉行首的 "1." "2、" "-" "•" 等列表编号
    static func stripListPrefix(_ text: String) -> String {
        let pattern = "^\\s*(?:[0-9]{1,2}\\s*[.、)）:：]|[-•·])\\s*"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let r = Range(match.range, in: text) else { return text }
        let stripped = String(text[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? text : stripped
    }
}
