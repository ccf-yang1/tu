import Foundation

/// 触发源语义（§5.3）：只有「重新进入同一个 tab」才允许回显；点 chip / 换一批 / 重试永远发新请求。
enum Trigger {
    case reenterTab
    case tapChip
    case freshBatch
    case retry
}

enum GenerationState {
    case idle
    case streaming(insight: AnalysisInsight?, replies: [String], progress: String)
    case done(ReplyResult)
    case plain(String)
    case failed(message: String, canRetry: Bool, showDiag: Bool)
}

struct GenerateRequest {
    let tab: KeyboardTab
    /// reply = 按人设生成回复 / 改写 / 译文；analyze = 「读懂TA」只做分析
    let kind: AIRequestKind
    let input: String
    let context: [String]
    let persona: Persona
    let object: ObjectProfile?
    let model: APIModel
    let config: AppConfig
    let translateTarget: String
}

/// 流式状态机：占位 → 逐行渲染洞察 / 回复 → 完成 / 失败；取消时已收到的部分不丢。
@MainActor
final class AICoordinator {
    var onChange: (() -> Void)?

    private(set) var tab: KeyboardTab = .reply
    private(set) var state: GenerationState = .idle
    /// 当前（或最近一次）请求的类型：UI 据此区分「人设回复」与「读懂TA 分析」
    private(set) var kind: AIRequestKind = .reply

    private struct Shown {
        let tab: KeyboardTab
        let fingerprint: String
        let result: ReplyResult
        let at: Date
    }

    private var lastShown: Shown?
    private var variation = 0
    private var runID = UUID()
    private var task: Task<Void, Never>?
    private var receivedCount = 0

    /// 2 分钟内的结果可用于回显；顶栏 AI 按钮上的小圆点也据此显示
    var hasResult: Bool {
        guard let shown = lastShown else { return false }
        return Date().timeIntervalSince(shown.at) < 300
    }

    var isStreaming: Bool {
        if case .streaming = state { return true }
        return false
    }

    // MARK: - Tab

    func setTab(_ newTab: KeyboardTab) {
        guard tab != newTab else { return }
        tab = newTab
        kind = .reply
        variation = 0
        task?.cancel()
        task = nil
        runID = UUID()
        state = .idle
    }

    /// 回到空态（例如没有输入内容时进入 AI 态）
    func showIdle(tab newTab: KeyboardTab) {
        tab = newTab
        kind = .reply
        task?.cancel()
        task = nil
        runID = UUID()
        state = .idle
        onChange?()
    }

    // MARK: - Trigger

    func handle(_ trigger: Trigger, request req: GenerateRequest) {
        let fingerprint = Self.fingerprint(request: req)
        let now = Date()
        kind = req.kind

        // 仅「重新进入同一个 tab」允许回显上次结果（3 分钟内且输入/场景/人设没变）
        if trigger == .reenterTab,
           let shown = lastShown,
           shown.tab == req.tab,
           shown.fingerprint == fingerprint,
           now.timeIntervalSince(shown.at) < 180 {
            state = .done(shown.result)
            onChange?()
            return
        }

        switch trigger {
        case .tapChip:
            variation = 0
        case .freshBatch:
            variation += 1
        case .retry:
            break
        case .reenterTab:
            variation = 0
        }

        let token = UUID()
        runID = token
        task?.cancel()
        receivedCount = 0
        let startProgress = req.kind == .analyze ? Progress.analyzing : Progress.understanding
        state = .streaming(insight: nil, replies: [], progress: startProgress)
        onChange?()

        let variationUsed = variation
        task = Task { [weak self] in
            guard let self else { return }
            await self.run(req: req, token: token, variation: variationUsed, fingerprint: fingerprint)
        }
    }

    /// 取消进行中的请求；keepPartial = true 时把已收到的洞察 / 回复保留为 done 结果
    func cancel(keepPartial: Bool) {
        task?.cancel()
        task = nil
        runID = UUID()
        guard case .streaming(let insight, let replies, _) = state else { return }
        if keepPartial, (!replies.isEmpty || !(insight?.isEmpty ?? true)) {
            let partial = ReplyResult(insight: insight, replies: replies)
            state = .done(partial)
            lastShown = Shown(tab: tab, fingerprint: "", result: partial, at: Date())
        } else {
            state = .idle
        }
        onChange?()
    }

    // MARK: - Pipeline

    private enum Progress {
        static let understanding = "正在读懂这句话…"
        static let analyzing = "正在分析潜在含义与心理…"
        static let analyzingDone = "正在整理分析…"
        static let composing = "正在组织回复…"
        static let streaming = "还在生成…"
        static let fallback = "正在准备结果…"
    }

    private func run(req: GenerateRequest, token: UUID, variation: Int, fingerprint: String) async {
        let cfg = req.config
        let messages: [ChatMessage]
        if req.kind == .analyze {
            messages = PromptBuilder.buildInsightMessages(
                config: cfg,
                object: req.object,
                input: req.input,
                contextMessages: req.context,
                variation: variation
            )
        } else {
            messages = PromptBuilder.buildMessages(
                tab: req.tab,
                config: cfg,
                persona: req.persona,
                object: req.object,
                input: req.input,
                contextMessages: req.context,
                sourceLanguage: "自动检测",
                targetLanguage: req.translateTarget,
                variation: variation
            )
        }
        let temperature: Double = variation > 0 ? 0.95 : 0.8

        var attempt = 0
        while true {
            do {
                try await streamOnce(req: req, messages: messages, temperature: temperature, token: token, fingerprint: fingerprint)
                return
            } catch is CancellationError {
                return
            } catch let apiError as APIError {
                if case .cancelled = apiError { return }
                if runID != token { return }
                // 首字前才允许自动重试一次（已经开始输出后绝不重试）
                if attempt == 0, receivedCount == 0, apiError.isTransientForRetry {
                    attempt += 1
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled || runID != token { return }
                    continue
                }
                fail(with: apiError)
                return
            } catch {
                if runID != token { return }
                if attempt == 0, receivedCount == 0, (error as? APIError)?.isTransientForRetry == true {
                    attempt += 1
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled || runID != token { return }
                    continue
                }
                fail(with: error)
                return
            }
        }
    }

    private func streamOnce(
        req: GenerateRequest,
        messages: [ChatMessage],
        temperature: Double,
        token: UUID,
        fingerprint: String
    ) async throws {
        let cfg = req.config
        let parser = NDJSONParser()
        var received = 0
        let stream = ChatStream.stream(
            model: req.model,
            messages: messages,
            temperature: temperature,
            idleTimeout: max(5, cfg.general.streamIdleTimeout)
        )
        for try await piece in stream {
            if Task.isCancelled || runID != token { return }
            received += 1
            receivedCount = received
            let events = parser.feed(piece)
            if !events.isEmpty {
                apply(events: events)
            }
        }
        if Task.isCancelled || runID != token { return }

        if received == 0 {
            // 端点不支持 stream（返回整包 JSON）或一个 data: 行都没有 → 回退非流式 + 旧解析器
            try await fallbackNonStreaming(req: req, messages: messages, token: token, fingerprint: fingerprint)
            return
        }

        let expected = expectedCount(for: req)
        let tail = parser.finish(expectedCount: expected)
        if !tail.events.isEmpty {
            apply(events: tail.events)
        } else if let fallback = tail.fallback {
            handleFallbackParsed(fallback, req: req, token: token, fingerprint: fingerprint)
            return
        }
        finishStream(token: token, req: req, fingerprint: fingerprint)
    }

    private func fallbackNonStreaming(
        req: GenerateRequest,
        messages: [ChatMessage],
        token: UUID,
        fingerprint: String
    ) async throws {
        let cfg = req.config
        // 已进入非流式兜底：外层不再重复重试（APIClient.chat 内部已重试一次）
        receivedCount = 1
        let raw = try await APIClient.chat(
            model: req.model,
            messages: messages,
            timeout: max(10, cfg.general.streamIdleTimeout),
            filterReasoning: cfg.promptTemplates.filterReasoning
        )
        guard !Task.isCancelled, runID == token else { return }
        let expected = expectedCount(for: req)
        let parsedAll = NDJSONParser.parseAll(raw, expectedCount: expected)
        if !parsedAll.events.isEmpty {
            finishWith(result: NDJSONParser.result(from: parsedAll.events), req: req, fingerprint: fingerprint)
            return
        }
        if let fallback = parsedAll.fallback {
            handleFallbackParsed(fallback, req: req, token: token, fingerprint: fingerprint)
            return
        }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            finishWith(result: ReplyResult(insight: nil, replies: []), req: req, fingerprint: fingerprint)
        } else if cfg.promptTemplates.allowNonJSONEditable {
            state = .plain(text)
            onChange?()
        } else {
            finishWith(result: ReplyResult(insight: nil, replies: []), req: req, fingerprint: fingerprint)
        }
    }

    private func handleFallbackParsed(_ parsed: ParsedResponse, req: GenerateRequest, token: UUID, fingerprint: String) {
        guard runID == token else { return }
        switch parsed {
        case .list(let items):
            finishWith(result: ReplyResult(insight: nil, replies: items), req: req, fingerprint: fingerprint)
        case .plain(let text):
            if req.config.promptTemplates.allowNonJSONEditable {
                state = .plain(text)
                onChange?()
            } else {
                state = .failed(message: "模型返回格式异常", canRetry: true, showDiag: false)
                onChange?()
            }
        }
    }

    private func apply(events: [NDJSONEvent]) {
        guard case .streaming(var insight, var replies, _) = state else { return }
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
        let progress: String
        if kind == .analyze {
            progress = insight == nil ? Progress.analyzing : Progress.analyzingDone
        } else if insight == nil {
            progress = Progress.understanding
        } else if replies.isEmpty {
            progress = Progress.composing
        } else {
            progress = Progress.streaming
        }
        state = .streaming(insight: insight, replies: replies, progress: progress)
        onChange?()
    }

    private func finishStream(token: UUID, req: GenerateRequest, fingerprint: String) {
        guard runID == token else { return }
        guard case .streaming(let insight, let replies, _) = state else { return }
        finishWith(result: ReplyResult(insight: insight, replies: replies), req: req, fingerprint: fingerprint)
    }

    private func finishWith(result: ReplyResult, req: GenerateRequest, fingerprint: String) {
        var result = result
        if req.kind == .analyze {
            // 读懂TA 只展示分析卡，不产出人设回复
            result.replies = []
        } else {
            result.replies = NDJSONParser.normalizeReplies(
                result.replies,
                expectedCount: max(1, req.config.replySettings.resultCount)
            )
        }
        let hasInsight = !(result.insight?.isEmpty ?? true)
        let hasUsable = req.kind == .analyze ? hasInsight : (!result.replies.isEmpty || hasInsight)
        if !hasUsable {
            state = .failed(message: "模型返回为空，稍后重试", canRetry: false, showDiag: false)
            onChange?()
            return
        }
        lastShown = Shown(
            tab: req.tab,
            fingerprint: fingerprint,
            result: result,
            at: Date()
        )
        state = .done(result)
        onChange?()
    }

    private func fail(with error: Error) {
        let info = Self.userFacing(error)
        state = .failed(message: info.message, canRetry: info.canRetry, showDiag: info.showDiag)
        onChange?()
    }

    // MARK: - Helpers

    private func expectedCount(for req: GenerateRequest) -> Int {
        req.kind == .analyze ? 1 : max(1, req.config.replySettings.resultCount)
    }

    static func fingerprint(request req: GenerateRequest) -> String {
        let obj = req.object
        return [
            req.tab.rawValue,
            req.kind.rawValue,
            TabTask.prompt(tab: req.tab),
            req.config.promptTemplates.replyTemplate,
            req.config.promptTemplates.rewriteTemplate,
            req.config.promptTemplates.translationTemplate,
            req.persona.id.uuidString,
            req.persona.personaDescription,
            req.persona.role,
            req.persona.exampleMessage,
            obj?.id.uuidString ?? "-",
            obj?.relation ?? "-",
            String(format: "%.2f", obj?.intimacy ?? -1),
            req.translateTarget,
            String(req.config.replySettings.resultCount),
            String(req.config.general.showInsight),
            String(req.config.replySettings.length),
            String(req.config.replySettings.tone),
            String(req.config.replySettings.emojiCount),
            req.context.joined(separator: "\u{1F}"),
            req.input
        ].joined(separator: "|")
    }

    /// 键盘上只显示一行用户能看懂的话，不出现 host、key 尾号等诊断字段
    static func userFacing(_ error: Error) -> (message: String, canRetry: Bool, showDiag: Bool) {
        if let apiError = error as? APIError {
            switch apiError {
            case .noFullAccess:
                return ("未开启「允许完全访问」，无法联网", false, true)
            case .invalidURL:
                return ("请先在主 App 配置接口地址", false, false)
            case .missingConfig:
                return ("请先在主 App 配置模型", false, false)
            case .network:
                return ("网络不可用", true, false)
            case .timeout:
                return ("响应超时，已取消", true, false)
            case .cancelled:
                return ("已取消", false, false)
            case .http(let code, _):
                switch code {
                case 401, 403: return ("API Key 无效或无权限", false, true)
                case 404: return ("接口地址不存在，请检查 Base URL", false, true)
                case 429: return ("请求太频繁，稍后再试", true, false)
                case 500...599: return ("模型服务异常，已重试 1 次", true, false)
                default: return ("请求失败（\(code)）", true, true)
                }
            case .empty:
                return ("模型返回为空，稍后重试", false, false)
            case .malformed:
                return ("模型返回格式异常", false, false)
            }
        }
        if let urlError = error as? URLError {
            if urlError.code == .timedOut { return ("响应超时，已取消", true, false) }
            if urlError.code == .cancelled { return ("已取消", false, false) }
            return ("网络不可用", true, false)
        }
        if error is CancellationError {
            return ("已取消", false, false)
        }
        return ("请求失败，可重试", true, false)
    }
}
