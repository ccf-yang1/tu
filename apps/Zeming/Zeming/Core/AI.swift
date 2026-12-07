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
    /// 单次回复最多多少 token。推理模型的思考也算在里面
    var maxTokens: Int
    /// 思考档位：low / medium / high / max，只对 MiniMax M3.1 系列生效
    var effort: String

    static let fallback = AIConfig(
        baseURL: AIEndpoint.defaultBase,
        model: "MiniMax-M3.1-Flash",
        token: "",
        groupId: "",
        count: 6,
        timeout: 180
    )

    static let timeoutOptions = [60, 120, 180, 300, 600]
    static let tokenOptions = [8000, 16000, 32000, 64000]
    static let effortOptions = ["low", "medium", "high", "max"]

    static func effortLabel(_ e: String) -> String {
        switch e {
        case "low": return "低"
        case "medium": return "中"
        case "high": return "高"
        case "max": return "最高"
        default: return e
        }
    }

    init(baseURL: String, model: String, token: String, groupId: String, count: Int,
         timeout: Int = 180, maxTokens: Int = 16000, effort: String = "low") {
        self.baseURL = baseURL
        self.model = model
        self.token = token
        self.groupId = groupId
        self.count = count
        self.timeout = timeout
        self.maxTokens = maxTokens
        self.effort = effort
    }

    enum CodingKeys: String, CodingKey {
        case baseURL, model, token, groupId, count, timeout, maxTokens, effort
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
        let savedTokens = try c.decodeIfPresent(Int.self, forKey: .maxTokens) ?? 16000
        maxTokens = (2000...200_000).contains(savedTokens) ? savedTokens : 16000
        let savedEffort = try c.decodeIfPresent(String.self, forKey: .effort) ?? "low"
        effort = AIConfig.effortOptions.contains(savedEffort) ? savedEffort : "low"
    }

    var isReady: Bool {
        !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
            && !model.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// 思考档位只发给 MiniMax M3.1，别的模型不认这个字段
    var sendsEffort: Bool {
        let m = model.lowercased()
        return m.contains("m3.1") || m.contains("m3-1") || m.contains("m3_1")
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

/// 这次取名用的是哪一刻：点按钮的瞬间，还是用户自己指定的时间
enum AIMomentKind: String, Codable {
    case now
    case fixed

    var isNow: Bool { self == .now }
    var shortName: String { self == .now ? "现在" : "指定" }
}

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
    /// 取名的时刻，精确到秒；老收藏没有这个字段
    var tapStamp: String? = nil
    /// now / fixed；老收藏都是「点击那一刻」，没有这个字段时按 now 处理
    var momentKind: String? = nil
    /// 模型这次的原话，留着调提示词用；老收藏没有
    var raw: String? = nil

    var isNowMoment: Bool { momentKind != AIMomentKind.fixed.rawValue }

    var dayText: String {
        let p = date.split(separator: "-")
        guard p.count == 3, let y = Int(p[0]), let m = Int(p[1]), let d = Int(p[2]) else { return date }
        return "\(y) 年 \(m) 月 \(d) 日"
    }

    var timeText: String {
        clockText + " · " + shichen
    }

    /// 取名时刻的时分；没有则退回排盘格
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
        ("{{moment}}", "取名时刻（现在或指定；日期、星期、真太阳时、时辰）"),
        ("{{bazi}}", "四柱八字"),
        ("{{dayMaster}}", "日主与强弱"),
        ("{{counts}}", "明面五行个数"),
        ("{{direction}}", "宜补方向与说明"),
        ("{{count}}", "要几个名字")
    ]

    static let template = """
    你是一位精通汉语音韵、字义与典籍出处的起名顾问，擅长把八字五行翻译成真正能用、好听、不撞名的双字名。

    宝宝姓氏：{{surname}}
    时刻信息：{{moment}}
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

    static func render(_ template: String, row: BaziRow, surname: String, count: Int,
                       tap: Date? = nil, kind: AIMomentKind = .now) -> String {
        var out = template
        let moment: String
        if let tap = tap {
            let full = AIService.tapFormatter.string(from: tap)
            let hm = String(full.suffix(8).prefix(5))
            if kind.isNow {
                moment = "\(row.date)（\(row.week)）取名时刻 \(hm)（\(full)），取自点击按钮那一秒；排盘按 \(row.time) 这一格，真太阳时 \(clock(row.trueTime))，\(row.shichen)"
            } else {
                moment = "\(row.date)（\(row.week)）指定时刻 \(hm)（\(full)），排盘按 \(row.time) 这一格，真太阳时 \(clock(row.trueTime))，\(row.shichen)"
            }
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

/// 这次请求的元信息，失败时一并显示，省得猜
struct ChatMeta {
    var model: String = ""
    var effort: String = ""
    var finish: String = ""
    var promptTokens: Int?
    var completionTokens: Int?

    static let none = ChatMeta()

    var text: String {
        var parts: [String] = []
        if !model.isEmpty { parts.append(model) }
        if !effort.isEmpty { parts.append("思考 " + AIConfig.effortLabel(effort)) }
        if !finish.isEmpty { parts.append("finish=" + finish) }
        if let c = completionTokens { parts.append("输出 \(c) tokens") }
        if let p = promptTokens { parts.append("输入 \(p)") }
        return parts.joined(separator: " · ")
    }
}

enum AIServiceError: LocalizedError {
    case noToken
    case badURL
    case http(Int, String)
    case api(String)
    /// 模型回了一段话，但不是 JSON
    case notJSON(String, ChatMeta)
    /// 是 JSON，但结构不对（没有 names、或全是空名）
    case badShape(String, ChatMeta)
    /// 输出被 max_tokens 截断，正文没写完
    case truncated(String, ChatMeta)
    /// 只有思考过程，正文一个字的答案都没有
    case thinkingOnly(String, ChatMeta)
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
        case .truncated:
            return "输出被上限截断了（finish_reason=length）。\n推理模型的思考也算在 max_tokens 里，思考把预算吃掉，正文还没开始写。把「最大输出」调大、或把「思考档位」降到「低」，再试一次。"
        case .thinkingOnly:
            return "模型只写了思考过程，正文是空的。\n这是推理模型的常见情况：思考用光了输出预算，或者还没想完就被截断。把「思考档位」降到「低」、「最大输出」调大，再试一次。"
        case .empty:
            return "模型返回了空内容。\n日志里是这次接口的原始响应，可以看看是不是被风控或额度拦了。"
        }
    }

    /// 失败时留给用户看的原始返回（提示词调优用）
    var rawLog: String? {
        switch self {
        case .http(_, let body):
            return body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : body
        case .notJSON(let raw, _), .badShape(let raw, _),
             .truncated(let raw, _), .thinkingOnly(let raw, _), .empty(let raw):
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : raw
        default:
            return nil
        }
    }

    /// 日志框标题
    var logTitle: String {
        switch self {
        case .http: return "接口原始响应"
        case .truncated, .thinkingOnly: return "模型思考过程（没有正文）"
        default: return "模型原始返回"
        }
    }

    var meta: ChatMeta {
        switch self {
        case .notJSON(_, let m), .badShape(_, let m), .truncated(_, let m), .thinkingOnly(_, let m):
            return m
        default:
            return .none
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
    /// 一次对话的完整结果：正文、思考、结束原因、token 用量
    struct ChatReply {
        var content: String = ""
        var reasoning: String = ""
        var meta: ChatMeta = .none
    }

    /// 发一次对话。正文与思考分开返回，绝不把思考当答案。
    static func chat(config: AIConfig,
                     messages: [[String: String]],
                     maxTokens: Int? = nil,
                     timeoutOverride: Int? = nil,
                     jsonMode: Bool = false) async throws -> ChatReply {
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

        let budget = min(200_000, max(2000, maxTokens ?? config.maxTokens))
        let seconds = min(900, max(20, timeoutOverride ?? config.timeout))
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = TimeInterval(seconds)
        req.setValue("Bearer " + config.token.trimmingCharacters(in: .whitespacesAndNewlines),
                     forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "model": config.model.trimmingCharacters(in: .whitespaces),
            "messages": messages,
            "max_tokens": budget
        ]
        // M3.1 系列的思考无法关闭，只能调档位；默认 max 会想很久，取名用低档就够
        if config.sendsEffort {
            body["reasoning_effort"] = config.effort
        }
        // JSON 模式：让服务端保证输出是 JSON 对象；个别兼容网关不认，400 时自动退回
        let useJSONMode = jsonMode
        if useJSONMode {
            body["response_format"] = ["type": "json_object"]
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = TimeInterval(seconds)
        cfg.timeoutIntervalForResource = TimeInterval(seconds + 30)
        cfg.waitsForConnectivity = true
        let session = URLSession(configuration: cfg)
        var (data, resp) = try await session.data(for: req)

        if useJSONMode,
           let http = resp as? HTTPURLResponse, http.statusCode == 400,
           (String(data: data, encoding: .utf8) ?? "").lowercased().contains("response_format") {
            body.removeValue(forKey: "response_format")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            (data, resp) = try await session.data(for: req)
        }

        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AIServiceError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        let envelope = try? JSONDecoder().decode(ChatEnvelope.self, from: data)
        if let code = envelope?.base_resp?.status_code, code != 0 {
            throw AIServiceError.api(envelope?.base_resp?.status_msg ?? "status_code \(code)")
        }
        let choice = envelope?.choices?.first
        let message = choice?.message
        var meta = ChatMeta(
            model: config.model,
            effort: config.sendsEffort ? config.effort : "",
            finish: choice?.finish_reason ?? "",
            promptTokens: envelope?.usage?.prompt_tokens,
            completionTokens: envelope?.usage?.completion_tokens
        )
        if meta.completionTokens == nil, let t = envelope?.usage?.total_tokens, let p = meta.promptTokens {
            meta.completionTokens = max(0, t - p)
        }

        let content = (message?.content ?? choice?.text ?? envelope?.reply ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let reasoning = (message?.reasoning_content ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if content.isEmpty && reasoning.isEmpty {
            throw AIServiceError.empty(String(data: data, encoding: .utf8) ?? "")
        }
        return ChatReply(content: content, reasoning: reasoning, meta: meta)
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
            throw AIServiceError.badShape(String(data: data, encoding: .utf8) ?? "",
                                          ChatMeta(model: config.model, finish: "models"))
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
        let reply = try await chat(
            config: config,
            messages: [["role": "user", "content": "只回复两个字：可以"]],
            maxTokens: 1200,
            timeoutOverride: min(config.timeout, 45)
        )
        if !reply.content.isEmpty { return reply.content }
        // 推理模型把预算全用在思考上也算连通
        return reply.reasoning.isEmpty ? "（空）" : "（思考已返回，正文为空）"
    }

    static let tapFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    static func generate(config: AIConfig, prompt: String, row: BaziRow, surname: String,
                         tap: Date? = nil, kind: AIMomentKind = .now) async throws -> AIResult {
        let messages: [[String: String]] = [
            ["role": "system", "content": prompt],
            ["role": "user", "content": "请严格按约定格式只输出 JSON。"]
        ]
        let reply = try await chat(config: config, messages: messages, jsonMode: true)
        let meta = reply.meta

        // 正文优先；正文空时，只有思考里确实写出了完整 JSON 才捡回来用
        var text = reply.content
        var json = extractJSON(text)
        if json == nil, text.isEmpty, !reply.reasoning.isEmpty {
            if let j = extractJSON(reply.reasoning) {
                json = j
                text = j
            }
        }

        guard let json else {
            if reply.content.isEmpty {
                if meta.finish == "length" {
                    throw AIServiceError.truncated(reply.reasoning, meta)
                }
                throw AIServiceError.thinkingOnly(reply.reasoning, meta)
            }
            if meta.finish == "length" {
                throw AIServiceError.truncated(reply.content, meta)
            }
            throw AIServiceError.notJSON(reply.content, meta)
        }
        guard let payload = try? JSONDecoder().decode(AIPayload.self, from: Data(json.utf8)) else {
            throw AIServiceError.badShape(text, meta)
        }
        let names = (payload.names ?? []).compactMap { $0.normalized }
        guard !names.isEmpty else { throw AIServiceError.badShape(text, meta) }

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
            momentKind: tap == nil ? nil : kind.rawValue,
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
            let finish_reason: String?
        }
        struct Usage: Decodable {
            let prompt_tokens: Int?
            let completion_tokens: Int?
            let total_tokens: Int?
        }
        struct BaseResp: Decodable {
            let status_code: Int?
            let status_msg: String?
        }
        let choices: [Choice]?
        let reply: String?
        let base_resp: BaseResp?
        let usage: Usage?
    }

    struct AIPayload: Decodable {
        let summary: String?
        let names: [AINameRaw]?
    }
}
