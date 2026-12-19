import Foundation

struct StreamRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double
    let stream: Bool
}

struct StreamDelta: Decodable {
    struct Choice: Decodable {
        struct Delta: Decodable {
            let content: String?
        }
        let delta: Delta?
        let finish_reason: String?
    }
    let choices: [Choice]?
}

/// SSE 流式客户端（OpenAI 兼容 /chat/completions, stream: true）。
///
/// - timeoutIntervalForRequest 是「两个数据包之间的空闲超时」，长回答持续吐字就不会超时；
/// - 端点不支持 stream（整包 JSON 返回）时一个 token 都不会 yield，调用方据此回落非流式；
/// - 取消外层 Task → onTermination 取消内部 task → 连接关闭。
enum ChatStream {
    static func stream(
        model: APIModel,
        messages: [ChatMessage],
        temperature: Double = 0.8,
        idleTimeout: TimeInterval = 20,
        resourceTimeout: TimeInterval? = nil
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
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

                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    request.httpBody = try JSONEncoder().encode(StreamRequest(
                        model: modelName,
                        messages: messages,
                        temperature: temperature,
                        stream: true
                    ))

                    let configuration = URLSessionConfiguration.ephemeral
                    configuration.timeoutIntervalForRequest = max(5, idleTimeout)
                    let total = resourceTimeout ?? max(60, idleTimeout * 4)
                    configuration.timeoutIntervalForResource = total
                    configuration.waitsForConnectivity = false
                    let session = URLSession(configuration: configuration)
                    defer { session.finishTasksAndInvalidate() }

                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw APIError.malformed("没有 HTTP 响应")
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line
                            if body.count > 2048 { break }
                        }
                        var detail = Self.errorDetail(from: body) ?? String(body.prefix(300))
                        if http.statusCode == 429,
                           let retryAfter = http.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !retryAfter.isEmpty {
                            detail += "（\(retryAfter) 秒后可重试）"
                        }
                        throw APIError.http(http.statusCode, detail)
                    }

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let chunk = try? JSONDecoder().decode(StreamDelta.self, from: data),
                              let token = chunk.choices?.first?.delta?.content,
                              !token.isEmpty else {
                            continue
                        }
                        continuation.yield(token)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    let mapped = APIErrorMapper.map(error)
                    if let api = mapped as? APIError, case .cancelled = api {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: mapped)
                    }
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func errorDetail(from body: String) -> String? {
        guard let data = body.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let err = obj["error"] as? [String: Any], let message = err["message"] as? String {
            return message
        }
        if let message = obj["message"] as? String {
            return message
        }
        return nil
    }
}
