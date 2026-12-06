import Foundation

// MARK: - 大模型配置

struct AIConfig: Codable, Equatable {
    var baseURL: String
    var model: String
    var token: String
    var groupId: String
    var count: Int

    static let fallback = AIConfig(
        baseURL: "https://api.minimaxi.com/v1/text/chatcompletion_v2",
        model: "MiniMax-M2",
        token: "",
        groupId: "",
        count: 6
    )

    var isReady: Bool {
        !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
            && !model.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var maskedToken: String {
        let t = token.trimmingCharacters(in: .whitespaces)
        guard t.count > 8 else { return t.isEmpty ? "未填写" : "••••" }
        return String(t.prefix(4)) + "••••" + String(t.suffix(4))
    }
}

// MARK: - 模型返回的名字

struct AIName: Codable, Hashable, Identifiable {
    let name: String
    let pinyin: String
    let gender: String
    let main: String
    let elements: [String]
    let meaning: String
    let source: String
    let quote: String
    let reason: String

    var id: String { name + "|" + pinyin }

    var elementLabel: String {
        var out: [String] = []
        for e in elements where !out.contains(e) { out.append(e) }
        return out.joined()
    }
}

/// 兼容模型可能返回的多种字段名
struct AINameRaw: Decodable {
    let name: String?
    let pinyin: String?
    let py: String?
    let gender: String?
    let sex: String?
    let main: String?
    let elements: [String]?
    let els: [String]?
    let meaning: String?
    let mean: String?
    let source: String?
    let src: String?
    let quote: String?
    let reason: String?

    var normalized: AIName? {
        let n = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return nil }
        let p = pinyin ?? py ?? ""
        let g = gender ?? sex ?? "男"
        var els = elements ?? els ?? []
        els = els.filter { ZemLogic.elementsOrder.contains($0) }
        if els.isEmpty {
            // 从 main 推一个字
            if let m = main, ZemLogic.elementsOrder.contains(m) { els = [m] }
        }
        var m = main ?? els.first ?? "金"
        if !ZemLogic.elementsOrder.contains(m) { m = els.first ?? "金" }
        return AIName(
            name: n,
            pinyin: p,
            gender: g.contains("女") ? "女" : "男",
            main: m,
            elements: els.isEmpty ? [m] : els,
            meaning: meaning ?? mean ?? "",
            source: source ?? src ?? "",
            quote: quote ?? "",
            reason: reason ?? ""
        )
    }
}

// MARK: - 一次 AI 取名结果（整体可收藏）

struct AIResult: Codable, Hashable, Identifiable {
    var id: String
    var createdAt: Date
    var surname: String
    var date: String
    var week: String
    var time: String
    var trueTime: String
    var shichen: String
    var bazi: String
    var dayMaster: String
    var strength: String
    var counts: String
    var direction: String
    var summary: String
    var names: [AIName]
    var model: String

    var dayText: String {
        let p = date.split(separator: "-")
        guard p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]) else { return date }
        return "\(y) 年 \(m) 月 \(d) 日"
    }

    var timeText: String {
        time + " · " + shichen
    }

    /// 真太阳时只留时分
    var trueClock: String {
        let parts = trueTime.split(separator: " ")
        return parts.last.map(String.init) ?? trueTime
    }
}

// MARK: - 提示词

enum AIPrompt {
    static let placeholderHelp: [(String, String)] = [
        ("{{surname}}", "姓氏"),
        ("{{moment}}", "出生时刻（日期、星期、北京时间、真太阳时、时辰）"),
        ("{{bazi}}", "四柱八字"),
        ("{{dayMaster}}", "日主与强弱"),
        ("{{counts}}", "明面五行个数"),
        ("{{direction}}", "宜补方向与说明"),
        ("{{count}}", "要几个名字")
    ]

    static let template = """
    你是一位精通汉语音韵、字义与典籍出处的起名顾问，擅长把八字五行翻译成真正能用、好听、不撞名的双字名。

    宝宝姓氏：{{surname}}
    出生时刻：{{moment}}
    四柱八字：{{bazi}}
    日主与强弱：{{dayMaster}}
    五行个数：{{counts}}
    宜补方向：{{direction}}

    取名要求：
    1. 一共取 {{count}} 个双字名（不含姓），男女各一半，按先男后女排列。
    2. 名字要能日常使用：不用生僻字、不用多音字、不堆砌华丽字，避开「子轩」「梓涵」「浩然」「若汐」这类高重名组合。
    3. 参考宜补方向，但不要为凑五行牺牲读音和字义。每个名字至少有一个字落在宜补方向上，并在 reason 里说清补了什么。
    4. 出处优先从《诗经》《楚辞》、唐诗宋词、先秦诸子、史传名篇里找；找不到合适原句时，用山川、四时意象，source 写「山川意象」或「四时意象」，quote 留空字符串。绝对不要编造原句。
    5. 与姓氏连读要顺口，注意谐音不雅、声调全同、拗口的情况。
    6. meaning 不超过 20 字，说字义与气质；reason 不超过 45 字，说为什么适合这一盘；summary 不超过 40 字，总述这组名字的思路。
    7. 只输出 JSON，不要解释，不要 markdown 代码块，不要在 JSON 前后加任何文字。

    JSON 格式：
    {
      "summary": "一句话总述这组名字的思路",
      "names": [
        {
          "name": "双字名，不含姓",
          "pinyin": "带声调拼音，两个字用空格分开",
          "gender": "男 或 女",
          "elements": ["木", "金"],
          "main": "金",
          "meaning": "字义与气质",
          "source": "《诗经·鲁颂·泮水》",
          "quote": "原句；意象类留空字符串",
          "reason": "为什么适合这一盘"
        }
      ]
    }
    """

    static func render(_ template: String, row: BaziRow, surname: String, count: Int) -> String {
        var out = template
        let moment = "\(row.date)（\(row.week)）北京时间 \(row.time)，真太阳时 \(clock(row.trueTime))，\(row.shichen)"
        let direction = row.direction + (row.directionNote.isEmpty ? "" : "（\(row.directionNote)）")
        let pairs: [(String, String)] = [
            ("{{surname}}", surname),
            ("{{moment}}", moment),
            ("{{bazi}}", row.bazi),
            ("{{dayMaster}}", row.dayMaster + " " + row.strength),
            ("{{counts}}", row.counts),
            ("{{direction}}", direction),
            ("{{count}}", "\(count)")
        ]
        for (k, v) in pairs {
            out = out.replacingOccurrences(of: k, with: v)
        }
        return out
    }

    static func clock(_ text: String) -> String {
        let parts = text.split(separator: " ")
        return parts.last.map(String.init) ?? text
    }
}

// MARK: - 请求

enum AIServiceError: LocalizedError {
    case noToken
    case badURL
    case http(Int, String)
    case api(String)
    case badJSON
    case empty

    var errorDescription: String? {
        switch self {
        case .noToken: return "还没有填 API Token。去「设置 → 大模型 API 配置」填一个就能用。"
        case .badURL: return "接口地址格式不对，检查一下 Base URL。"
        case .http(let code, let body):
            let snippet = body.count > 160 ? String(body.prefix(160)) + "…" : body
            return "请求失败（HTTP \(code)）。\n\(snippet)"
        case .api(let msg): return "模型返回错误：\(msg)"
        case .badJSON: return "模型没有按 JSON 格式返回，可以再试一次，或者在提示词里把「只输出 JSON」再强调一遍。"
        case .empty: return "模型返回了空内容，再试一次。"
        }
    }
}

enum AIService {
    /// 发一次对话，返回模型文本
    static func chat(config: AIConfig, messages: [[String: String]], maxTokens: Int = 6000) async throws -> String {
        guard config.isReady else { throw AIServiceError.noToken }
        guard var comp = URLComponents(string: config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw AIServiceError.badURL
        }
        let gid = config.groupId.trimmingCharacters(in: .whitespaces)
        if !gid.isEmpty {
            var items = comp.queryItems ?? []
            items.append(URLQueryItem(name: "GroupId", value: gid))
            comp.queryItems = items
        }
        guard let url = comp.url else { throw AIServiceError.badURL }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue("Bearer " + config.token.trimmingCharacters(in: .whitespacesAndNewlines),
                     forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": config.model.trimmingCharacters(in: .whitespaces),
            "messages": messages,
            "max_tokens": maxTokens,
            "temperature": 0.85
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 120
        cfg.timeoutIntervalForResource = 150
        let session = URLSession(configuration: cfg)
        let (data, resp) = try await session.data(for: req)

        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIServiceError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        let envelope = try? JSONDecoder().decode(ChatEnvelope.self, from: data)
        if let code = envelope?.base_resp?.status_code, code != 0 {
            throw AIServiceError.api(envelope?.base_resp?.status_msg ?? "status_code \(code)")
        }
        let content = envelope?.choices?.first?.message?.content
            ?? envelope?.choices?.first?.text
            ?? envelope?.reply
        guard let text = content, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIServiceError.empty
        }
        return text
    }

    static func ping(config: AIConfig) async throws -> String {
        let text = try await chat(
            config: config,
            messages: [["role": "user", "content": "只回复两个字：可以"]],
            maxTokens: 32
        )
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func generate(config: AIConfig, prompt: String, row: BaziRow, surname: String) async throws -> AIResult {
        let messages: [[String: String]] = [
            ["role": "system", "content": prompt],
            ["role": "user", "content": "请严格按约定格式只输出 JSON。"]
        ]
        let text = try await chat(config: config, messages: messages)
        guard let json = extractJSON(text),
              let payload = try? JSONDecoder().decode(AIPayload.self, from: Data(json.utf8)) else {
            throw AIServiceError.badJSON
        }
        let names = (payload.names ?? []).compactMap { $0.normalized }
        guard !names.isEmpty else { throw AIServiceError.badJSON }

        let stamp = Int(Date().timeIntervalSince1970)
        return AIResult(
            id: "ai-\(stamp)-\(row.id)",
            createdAt: Date(),
            surname: surname,
            date: row.date,
            week: row.week,
            time: row.time,
            trueTime: row.trueTime,
            shichen: row.shichen,
            bazi: row.bazi,
            dayMaster: row.dayMaster,
            strength: row.strength,
            counts: row.counts,
            direction: row.direction,
            summary: payload.summary ?? "",
            names: names,
            model: config.model
        )
    }

    /// 从可能带 markdown 围栏的文本里抠出 JSON
    static func extractJSON(_ text: String) -> String? {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.replacingOccurrences(of: "```json", with: "")
        s = s.replacingOccurrences(of: "```JSON", with: "")
        s = s.replacingOccurrences(of: "```", with: "")
        guard let start = s.firstIndex(of: "{"), let end = s.lastIndex(of: "}") else { return nil }
        return String(s[start...end])
    }

    struct ChatEnvelope: Decodable {
        struct Choice: Decodable {
            struct Msg: Decodable { let content: String? }
            let message: Msg?
            let text: String?
        }
        struct BaseResp: Decodable {
            let status_code: Int?
            let status_msg: String?
        }
        let choices: [Choice]?
        let reply: String?
        let base_resp: BaseResp?
    }

    struct AIPayload: Decodable {
        let summary: String?
        let names: [AINameRaw]?
    }
}
