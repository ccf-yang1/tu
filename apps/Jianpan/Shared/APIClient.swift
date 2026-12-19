import Foundation

enum APIError: LocalizedError {
    case missingConfig(String)
    case invalidURL
    case noFullAccess
    case network(String)
    case timeout
    case cancelled
    case http(Int, String)
    case empty(String)
    case malformed(String)

    var errorDescription: String? {
        switch self {
        case .missingConfig(let detail):
            return "API 配置不完整：\(detail)"
        case .invalidURL:
            return "Base URL 无效，请检查 API 配置"
        case .noFullAccess:
            return "未开启“允许完全访问”，无法联网。请到 设置 → 通用 → 键盘 → AI 聊天键盘 → 开启“允许完全访问”"
        case .network(let detail):
            return "网络不可用或连接失败：\(detail)"
        case .timeout:
            return "请求超时，已自动取消；可重试或缩短输入"
        case .cancelled:
            return "请求已取消"
        case .http(let code, let detail):
            switch code {
            case 401, 403: return "API Key 无效或无权限（\(code)）：\(detail)"
            case 404: return "接口地址不存在（404），请检查 Base URL"
            case 429:
                return detail.isEmpty ? "请求太频繁（429），稍后再试" : "请求太频繁（429）：\(detail)"
            case 500...599: return "模型服务暂时异常（\(code)）：\(detail)"
            default: return "请求失败（\(code)）：\(detail)"
            }
        case .empty(let detail):
            return detail.isEmpty ? "模型返回为空，请重试或调整提示语模板" : detail
        case .malformed(let detail):
            return "模型返回格式异常：\(detail)"
        }
    }

    var canRetry: Bool {
        switch self {
        case .timeout, .network:
            return true
        case .http(let code, _):
            return (500...599).contains(code) || code == 429
        default:
            return false
        }
    }

    /// 尚未收到任何内容时允许自动重试一次的错误（首字前 5xx / 网络抖动 / 超时）
    var isTransientForRetry: Bool {
        switch self {
        case .timeout, .network:
            return true
        case .http(let code, _):
            return (500...599).contains(code)
        default:
            return false
        }
    }
}

enum APIErrorMapper {
    static func map(_ error: Error) -> Error {
        if let api = error as? APIError { return api }
        if error is CancellationError { return APIError.cancelled }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled:
                return APIError.cancelled
            case .timedOut:
                return APIError.timeout
            default:
                let detail = "\(urlError.localizedDescription) [\(urlError.code.rawValue)]"
                return APIError.network(detail)
            }
        }
        return error
    }
}

enum APIClient {
    private struct CompletionRequest: Encodable {
        let model: String
        let messages: [ChatMessage]
        let temperature: Double
        let stream: Bool
    }

    private struct CompletionResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable {
                let content: String?
                let reasoning_content: String?
                let reasoning: String?
            }
            let message: Message?
            let finish_reason: String?
        }
        struct ErrorBody: Decodable {
            let message: String?
            let type: String?
            let code: String?
        }
        let choices: [Choice]?
        let error: ErrorBody?
    }

    /// 非流式请求：作为流式端点不兼容时的兜底，也供主 App 的连通性测试 / 工作台使用。
    static func chat(
        model: APIModel,
        messages: [ChatMessage],
        timeout: TimeInterval,
        filterReasoning: Bool = true
    ) async throws -> String {
        guard let url = model.chatCompletionsURL() else {
            throw APIError.invalidURL
        }
        let key = model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw APIError.missingConfig("缺少 API Key")
        }
        let modelName = model.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !modelName.isEmpty else {
            throw APIError.missingConfig("缺少模型名")
        }

        var attempt = 0
        while true {
            do {
                return try await performChat(
                    url: url,
                    key: key,
                    modelName: modelName,
                    messages: messages,
                    timeout: timeout,
                    filterReasoning: filterReasoning
                )
            } catch let apiError as APIError {
                if attempt == 0, apiError.isTransientForRetry {
                    attempt += 1
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled { throw APIError.cancelled }
                    continue
                }
                throw apiError
            }
        }
    }

    private static func performChat(
        url: URL,
        key: String,
        modelName: String,
        messages: [ChatMessage],
        timeout: TimeInterval,
        filterReasoning: Bool
    ) async throws -> String {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")

        let body = CompletionRequest(
            model: modelName,
            messages: messages,
            temperature: 0.7,
            stream: false
        )
        request.httpBody = try JSONEncoder().encode(body)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        do {
            // 键盘扩展刚被拉起时网络栈可能还没就绪，常见 -1009 / 连接丢失，稍等重试一次
            let result: (Data, URLResponse)
            do {
                result = try await session.data(for: request)
            } catch let first as URLError
                where first.code == .networkConnectionLost
                    || first.code == .notConnectedToInternet
                    || first.code == .cannotConnectToHost {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                result = try await session.data(for: request)
            }
            let data = result.0
            let response = result.1

            guard let http = response as? HTTPURLResponse else {
                throw APIError.malformed("没有 HTTP 响应")
            }
            guard (200..<300).contains(http.statusCode) else {
                var detail = parseErrorDetail(data) ?? String((String(data: data, encoding: .utf8) ?? "").prefix(160))
                if http.statusCode == 429 {
                    if let retryAfter = http.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines), !retryAfter.isEmpty {
                        detail += detail.isEmpty ? "\(retryAfter) 秒后可重试" : "（\(retryAfter) 秒后可重试）"
                    }
                }
                throw APIError.http(http.statusCode, detail)
            }

            let decoded: CompletionResponse
            do {
                decoded = try JSONDecoder().decode(CompletionResponse.self, from: data)
            } catch {
                throw APIError.malformed("响应不是合法 JSON")
            }

            if let err = decoded.error?.message, !err.isEmpty {
                throw APIError.http(http.statusCode, err)
            }

            guard let choice = decoded.choices?.first,
                  let message = choice.message else {
                throw APIError.empty("模型没有返回 choices")
            }

            let rawContent = message.content ?? ""
            let content = filterReasoning ? ResponseParser.stripThinking(rawContent) : rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
            if content.isEmpty {
                let onlyReasoning = !(message.reasoning_content ?? "").isEmpty || !(message.reasoning ?? "").isEmpty
                throw APIError.empty(onlyReasoning ? "模型只返回了思考内容，未给出最终答案" : "模型返回为空，请重试或调整提示语模板")
            }
            return content
        } catch let error as APIError {
            throw error
        } catch let urlError as URLError {
            let mapped = APIErrorMapper.map(urlError)
            throw mapped
        }
    }

    private static func parseErrorDetail(_ data: Data) -> String? {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any], let message = err["message"] as? String {
                return message
            }
            if let message = obj["message"] as? String {
                return message
            }
        }
        return nil
    }
}
