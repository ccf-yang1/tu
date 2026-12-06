import Foundation

// MARK: - 接口地址

/// 把用户填的各种写法，统一成 OpenAI 兼容的
/// `https://host/v1/chat/completions`。
/// 三条规则：强制 https（App Transport Security 只放行 https）、
/// 只填到 `/v1` 时自动补 `/chat/completions`、旧版 chatcompletion_v2 自动改名。
enum AIEndpoint {
    static let defaultBase = "https://api.minimaxi.com/v1"

    struct Resolved {
        let url: URL?
        /// 实际会请求的完整地址，给界面回显
        let display: String
        /// 有问题时的中文说明
        let problem: String?
        var isOK: Bool { url != nil && problem == nil }
    }

    static func resolve(_ raw: String) -> Resolved {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else {
            return Resolved(url: nil, display: "", problem: "接口地址是空的")
        }

        // 1. 没写协议、或写了 http，一律按 https 处理
        let lower = s.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            s = "https://" + s
        } else if lower.hasPrefix("http://") {
            s = "https://" + String(s.dropFirst("http://".count))
        }

        // 2. 旧接口路径改成 OpenAI 兼容路径
        s = s.replacingOccurrences(of: "/text/chatcompletion_v2", with: "/chat/completions")
        s = s.replacingOccurrences(of: "/text/chatcompletion_pro", with: "/chat/completions")
        s = s.replacingOccurrences(of: "/text/chatcompletion", with: "/chat/completions")

        while s.hasSuffix("/") { s.removeLast() }

        // 3. 只到域名或 /v1 时补齐
        if let comp = URLComponents(string: s) {
            let path = comp.path
            if !path.hasSuffix("/chat/completions") {
                if path.isEmpty || path == "/" {
                    s += "/v1/chat/completions"
                } else {
                    s += "/chat/completions"
                }
            }
        }

        guard let url = URL(string: s),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty else {
            return Resolved(url: nil, display: s, problem: "接口地址格式不对，示例：https://api.minimaxi.com/v1")
        }
        return Resolved(url: url, display: s, problem: nil)
    }

    /// 同一份地址推出模型列表地址：`/v1/chat/completions` → `/v1/models`
    static func models(from raw: String) -> Resolved {
        let chat = resolve(raw)
        guard let url = chat.url else { return chat }
        var s = url.absoluteString
        if s.hasSuffix("/chat/completions") {
            s = String(s.dropLast("/chat/completions".count))
        }
        s += "/models"
        guard let out = URL(string: s) else {
            return Resolved(url: nil, display: s, problem: chat.problem ?? "模型列表地址拼不出来")
        }
        return Resolved(url: out, display: s, problem: chat.problem)
    }
}

// MARK: - 大模型配置

struct AIConfig: Codable, Equatable {
    var baseURL: String
    var model: String
    var token: String
    var groupId: String
    var count: Int
    /// 单次请求最多等多久（秒）
    var timeout: Int

    static let fallback = AIConfig(
        baseURL: AIEndpoint.defaultBase,
        model: "MiniMax-M3.1-Flash",
        token: "",
        groupId: "",
        count: 6,
        timeout: 180
    )

    static let timeoutOptions = [60, 120, 180, 300, 600]

    init(baseURL: String, model: String, token: String, groupId: String, count: Int, timeout: Int = 180) {
        self.baseURL = baseURL
        self.model = model
        self.token = token
        self.groupId = groupId
        self.count = count
        self.timeout = timeout
    }

    enum CodingKeys: String, CodingKey {
        case baseURL, model, token, groupId, count, timeout
    }

    /// 逐字段兜底：老版本存下的配置没有 timeout 字段，不能整份解不出来
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        baseURL = try c.decodeIfPresent(String.self, forKey: .baseURL) ?? AIEndpoint.defaultBase
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? "MiniMax-M3.1-Flash"
        token = try c.decodeIfPresent(String.self, forKey: .token) ?? ""
        groupId = try c.decodeIfPresent(String.self, forKey: .groupId) ?? ""
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 6
        let saved = try c.decodeIfPresent(Int.self, forKey: .timeout) ?? 180
        timeout = (20...900).contains(saved) ? saved : 180
    }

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
    /// 点「AI 取名」那一秒，精确到秒；老收藏没有这个字段
    var tapStamp: String? = nil
    /// 模型这次的原话，留着调提示词用；老收藏没有
    var raw: String? = nil

    var dayText: String {
        let p = date.split(separator: "-")
        guard p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]) else { return date }
        return "\(y) 年 \(m) 月 \(d) 日"
    }

    var timeText: String {
        clockText + " · " + shichen
    }

    /// 点击时刻的时分；没有则退回排盘格
    var clockText: String {
        guard let stamp = tapStamp, stamp.count >= 16 else { return time }
        return String(stamp.suffix(8).prefix(5))
    }

    /// 精确到秒的那一行，比如 2027-03-01 10:07:23
    var tapText: String? {
        tapStamp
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

    static func render(_ template: String, row: BaziRow, surname: String, count: Int, tap: Date? = nil) -> String {
        var out = template
        let moment: String
        if let tap = tap {
            let full = AIService.tapFormatter.string(from: tap)
            let hm = String(full.suffix(8).prefix(5))
            moment = "\(row.date)（\(row.week)）出生/点击时刻 \(hm)（\(full)），排盘按 \(row.time) 这一格，真太阳时 \(clock(row.trueTime))，\(row.shichen)"
        } else {
            moment = "\(row.date)（\(row.week)）北京时间 \(row.time)，真太阳时 \(clock(row.trueTime))，\(row.shichen)"
        }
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
    /// 模型回了一段话，但不是 JSON
    case notJSON(String)
    /// 是 JSON，但结构不对（没有 names、或全是空名）
    case badShape(String)
    /// 一个字的正文都没有
    case empty(String)

    var errorDescription: String? {
        switch self {
        case .noToken: return "还没有填 API Token。去「设置 → 大模型 API 配置」填一个就能用。"
        case .badURL: return "接口地址必须是 https:// 开头，写到 /v1 就行，例如 https://api.minimaxi.com/v1。"
        case .http(let code, let body):
            let snippet = body.count > 160 ? String(body.prefix(160)) + "…" : body
            return "请求失败（HTTP \(code)）。\n\(snippet)"
        case .api(let msg): return "模型返回错误：\(msg)"
        case .notJSON:
            return "模型这次没有按 JSON 返回。\n原文记在下面的日志里，可以先复制出来看看它到底写了什么，再回去改提示词。"
        case .badShape:
            return "返回的内容是 JSON，但结构不对：没读到可用的 names。\n日志里是模型的原话，对照着调一下提示词里的字段名与格式。"
        case .empty:
            return "模型返回了空内容。\n日志里是这次接口的原始响应，可以看看是不是被风控或额度拦了。"
        }
    }

    /// 失败时留给用户看的原始返回（提示词调优用）
    var rawLog: String? {
        switch self {
        case .http(_, let body):
            return body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : body
        case .notJSON(let raw), .badShape(let raw), .empty(let raw):
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : raw
        default:
            return nil
        }
    }

    /// 日志框标题
    var logTitle: String {
        switch self {
        case .http: return "接口原始响应"
        default: return "模型原始返回"
        }
    }
}

/// 把系统错误翻译成用户能看懂的中文
enum AIErrorText {
    static func friendly(_ error: Error) -> String {
        let ns = error as NSError
        guard ns.domain == NSURLErrorDomain else { return error.localizedDescription }
        switch ns.code {
        case NSURLErrorAppTransportSecurityRequiresSecureConnection:
            return "接口地址要用 https://。\n系统不允许明文 http 请求，把地址改成 https 开头再试。"
        case NSURLErrorNotConnectedToInternet:
            return "手机没有联网。\nAI 取名要联网，排盘和名字库不受影响。"
        case NSURLErrorTimedOut:
            return "请求超时了。\n可以把「请求超时」调大（最长 600 秒），或把模型换成 MiniMax-M3 再试。"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
            return "连不上接口地址。\n检查一下接口地址，或者换个网络再试。"
        case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateUntrusted:
            return "HTTPS 握手失败。\n检查地址是否写错，或者网络是否被劫持。"
        default:
            return error.localizedDescription
        }
    }
}

enum AIService {
    /// 发一次对话，返回模型文本
    static func chat(config: AIConfig,
                     messages: [[String: String]],
                     maxTokens: Int = 8000,
                     timeoutOverride: Int? = nil) async throws -> String {
        guard config.isReady else { throw AIServiceError.noToken }
        let resolved = AIEndpoint.resolve(config.baseURL)
        guard let endpoint = resolved.url,
              var comp = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw AIServiceError.badURL
        }
        let gid = config.groupId.trimmingCharacters(in: .whitespaces)
        if !gid.isEmpty {
            var items = comp.queryItems ?? []
            items.append(URLQueryItem(name: "GroupId", value: gid))
            comp.queryItems = items
        }
        guard let url = comp.url else { throw AIServiceError.badURL }

        let seconds = min(900, max(20, timeoutOverride ?? config.timeout))
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = TimeInterval(seconds)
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
        cfg.timeoutIntervalForRequest = TimeInterval(seconds)
        cfg.timeoutIntervalForResource = TimeInterval(seconds + 30)
        cfg.waitsForConnectivity = true
        let session = URLSession(configuration: cfg)
        let (data, resp) = try await session.data(for: req)

        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIServiceError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        let envelope = try? JSONDecoder().decode(ChatEnvelope.self, from: data)
        if let code = envelope?.base_resp?.status_code, code != 0 {
            throw AIServiceError.api(envelope?.base_resp?.status_msg ?? "status_code \(code)")
        }
        let message = envelope?.choices?.first?.message
        let candidates = [message?.content, message?.reasoning_content, envelope?.choices?.first?.text, envelope?.reply]
        for c in candidates {
            let t = (c ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { return t }
        }
        throw AIServiceError.empty(String(data: data, encoding: .utf8) ?? "")
    }

    /// 拉取模型列表：GET /v1/models
    static func models(config: AIConfig, timeoutOverride: Int = 30) async throws -> [String] {
        guard !config.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIServiceError.noToken
        }
        let resolved = AIEndpoint.models(from: config.baseURL)
        guard let url = resolved.url else { throw AIServiceError.badURL }

        let seconds = min(60, max(10, timeoutOverride))
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = TimeInterval(seconds)
        req.setValue("Bearer " + config.token.trimmingCharacters(in: .whitespacesAndNewlines),
                     forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = TimeInterval(seconds)
        cfg.timeoutIntervalForResource = TimeInterval(seconds + 15)
        cfg.waitsForConnectivity = true
        let session = URLSession(configuration: cfg)
        let (data, resp) = try await session.data(for: req)

        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIServiceError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        let list = parseModelList(data)
        guard !list.isEmpty else {
            throw AIServiceError.badShape(String(data: data, encoding: .utf8) ?? "")
        }
        return list
    }

    /// 各家返回格式不一：OpenAI 的 {"data":[{"id":…}]}、MiniMax 的 {"model_list":[…]}、
    /// 也有直接给字符串数组或 {"models":["a","b"]} 的，都认。
    static func parseModelList(_ data: Data) -> [String] {
        var out: [String] = []

        func collect(_ any: Any, depth: Int = 0) {
            guard depth < 4 else { return }
            if let s = any as? String {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append(t) }
                return
            }
            if let arr = any as? [Any] {
                for item in arr { collect(item, depth: depth + 1) }
                return
            }
            guard let dict = any as? [String: Any] else { return }
            for key in ["id", "model", "model_name", "name", "model_id"] {
                if let v = dict[key] as? String {
                    let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty, !out.contains(t) { out.append(t) }
                    return
                }
            }
            for key in ["data", "models", "model_list", "result", "items"] {
                if let v = dict[key] { collect(v, depth: depth + 1) }
            }
        }

        if let obj = try? JSONSerialization.jsonObject(with: data, options: []) {
            collect(obj)
        }

        var seen = Set<String>()
        let cleaned = out.filter { seen.insert($0).inserted }
        // 排序时把 chat 类模型放前面，便于挑
        return cleaned.sorted { a, b in
            let ca = a.lowercased().contains("chat") || a.lowercased().contains("m3")
            let cb = b.lowercased().contains("chat") || b.lowercased().contains("m3")
            if ca != cb { return ca }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
    }

    static func ping(config: AIConfig) async throws -> String {
        let text = try await chat(
            config: config,
            messages: [["role": "user", "content": "只回复两个字：可以"]],
            maxTokens: 32,
            timeoutOverride: min(config.timeout, 45)
        )
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let tapFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func generate(config: AIConfig, prompt: String, row: BaziRow, surname: String, tap: Date? = nil) async throws -> AIResult {
        let messages: [[String: String]] = [
            ["role": "system", "content": prompt],
            ["role": "user", "content": "请严格按约定格式只输出 JSON。"]
        ]
        let text = try await chat(config: config, messages: messages)
        guard let json = extractJSON(text) else {
            throw AIServiceError.notJSON(text)
        }
        guard let payload = try? JSONDecoder().decode(AIPayload.self, from: Data(json.utf8)) else {
            throw AIServiceError.badShape(text)
        }
        let names = (payload.names ?? []).compactMap { $0.normalized }
        guard !names.isEmpty else { throw AIServiceError.badShape(text) }

        let stamp = Int(Date().timeIntervalSince1970)
        let trueText: String
        if let tap = tap {
            let shifted = tap.addingTimeInterval(TimeInterval(BaziCalc.trueOffsetMinutes(tap) * 60))
            trueText = BaziCalc.stamp.string(from: shifted)
        } else {
            trueText = row.trueTime
        }
        return AIResult(
            id: "ai-\(stamp)-\(row.id)",
            createdAt: Date(),
            surname: surname,
            date: row.date,
            week: row.week,
            time: row.time,
            trueTime: trueText,
            shichen: row.shichen,
            bazi: row.bazi,
            dayMaster: row.dayMaster,
            strength: row.strength,
            counts: row.counts,
            direction: row.direction,
            summary: payload.summary ?? "",
            names: names,
            model: config.model,
            tapStamp: tap.map { tapFormatter.string(from: $0) },
            raw: text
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
            struct Msg: Decodable {
            let content: String?
            let reasoning_content: String?
        }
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
