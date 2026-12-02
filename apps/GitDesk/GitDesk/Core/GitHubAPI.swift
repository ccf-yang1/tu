import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 只访问 api.github.com，不经过任何中间服务器。
struct GitHubAPI {
    var token: String
    var base = URL(string: "https://api.github.com")!

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 120
        config.httpAdditionalHeaders = ["User-Agent": "GitDesk/1.0"]
        return URLSession(configuration: config)
    }()

    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = ISO8601DateFormatter.gitDesk.date(from: raw)
                ?? ISO8601DateFormatter.gitDeskPlain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "无法解析时间 \(raw)")
        }
        return d
    }

    // MARK: - 基础请求

    private func url(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        guard var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw GitHubError.message("地址构造失败")
        }
        comps.percentEncodedPath = path
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw GitHubError.message("地址构造失败") }
        return url
    }

    @discardableResult
    private func send(_ method: String,
                      _ path: String,
                      query: [URLQueryItem] = [],
                      body: Data? = nil,
                      accept: String = "application/vnd.github+json") async throws -> Data {
        var req = URLRequest(url: try url(path, query: query))
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue(accept, forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await Self.session.data(for: req)
        } catch let error as URLError {
            throw GitHubError.network(Self.networkMessage(error))
        } catch {
            throw GitHubError.network(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw GitHubError.network("没有收到服务器响应")
        }
        if (200..<300).contains(http.statusCode) { return data }

        throw GitHubError.http(http.statusCode, Self.errorMessage(from: data))
    }

    private static func networkMessage(_ error: URLError) -> String {
        switch error.code {
        case .notConnectedToInternet: return "设备没有联网"
        case .timedOut: return "请求超时（20 秒），可能是网络被屏蔽"
        case .cannotFindHost, .cannotConnectToHost: return "连不上 api.github.com"
        case .networkConnectionLost: return "网络连接中断"
        case .secureConnectionFailed: return "TLS 握手失败"
        default: return error.localizedDescription
        }
    }

    private static func errorMessage(from data: Data) -> String {
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let message = obj["message"] as? String {
                if message.lowercased().contains("rate limit") {
                    return "已触发 GitHub 频率限制，等一会儿再试"
                }
                return message
            }
        }
        return ""
    }

    // MARK: - 用户与仓库

    func user() async throws -> GHUser {
        try Self.decoder.decode(GHUser.self, from: try await send("GET", "/user"))
    }

    func repos() async throws -> [RepoSummary] {
        let query = [
            URLQueryItem(name: "per_page", value: "100"),
            URLQueryItem(name: "sort", value: "pushed"),
            URLQueryItem(name: "affiliation", value: "owner,collaborator,organization_member"),
        ]
        let data = try await send("GET", "/user/repos", query: query)
        do {
            return try Self.decoder.decode([RepoSummary].self, from: data)
        } catch {
            throw GitHubError.decoding("仓库列表")
        }
    }

    func repo(fullName: String) async throws -> RepoSummary {
        let data = try await send("GET", "/repos/\(fullName)")
        do {
            return try Self.decoder.decode(RepoSummary.self, from: data)
        } catch {
            throw GitHubError.decoding("仓库信息")
        }
    }

    func createRepo(name: String, isPrivate: Bool, description: String?, autoInit: Bool) async throws -> RepoSummary {
        var payload: [String: Any] = [
            "name": name,
            "private": isPrivate,
            "auto_init": autoInit,
            "has_issues": false,
            "has_projects": false,
            "has_wiki": false,
        ]
        if let description, !description.isEmpty { payload["description"] = description }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let data = try await send("POST", "/user/repos", body: body)
        do {
            return try Self.decoder.decode(RepoSummary.self, from: data)
        } catch {
            throw GitHubError.decoding("新建仓库的返回")
        }
    }

    // MARK: - 目录与文件

    func contents(owner: String, repo: String, path: String, ref: String?) async throws -> [RepoEntry] {
        let query = ref.map { [URLQueryItem(name: "ref", value: $0)] } ?? []
        let data: Data
        do {
            data = try await send("GET", "/repos/\(owner)/\(repo)/contents/\(encodedPath(path))", query: query)
        } catch GitHubError.http(404, _) where path.isEmpty {
            // 空仓库调 /contents 会 404，这里当作空目录
            return []
        }
        // 目录返回数组，文件返回对象；这里只接受数组
        if let entries = try? Self.decoder.decode([RepoEntry].self, from: data) {
            return entries.sorted { a, b in
                if a.isDirectory != b.isDirectory { return a.isDirectory }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        }
        throw GitHubError.message("这个路径不是目录")
    }

    func fileData(owner: String, repo: String, path: String, ref: String?) async throws -> Data {
        let query = ref.map { [URLQueryItem(name: "ref", value: $0)] } ?? []
        return try await send("GET",
                              "/repos/\(owner)/\(repo)/contents/\(encodedPath(path))",
                              query: query,
                              accept: "application/vnd.github.raw+json")
    }

    func latestCommit(owner: String, repo: String, path: String, branch: String) async throws -> CommitInfo? {
        let query = [
            URLQueryItem(name: "path", value: path),
            URLQueryItem(name: "sha", value: branch),
            URLQueryItem(name: "per_page", value: "1"),
        ]
        let data = try await send("GET", "/repos/\(owner)/\(repo)/commits", query: query)
        guard let list = try? Self.decoder.decode([CommitInfo].self, from: data) else { return nil }
        return list.first
    }

    struct PutResult: Decodable {
        var commit: CommitInfo
        var content: Entry?

        struct Entry: Decodable {
            var sha: String
            var path: String
        }
    }

    func putFile(owner: String,
                 repo: String,
                 path: String,
                 data: Data,
                 message: String,
                 branch: String?,
                 sha: String?) async throws -> PutResult {
        var payload: [String: Any] = [
            "message": message,
            "content": data.base64EncodedString(),
        ]
        if let branch, !branch.isEmpty { payload["branch"] = branch }
        if let sha, !sha.isEmpty { payload["sha"] = sha }
        let body = try JSONSerialization.data(withJSONObject: payload)
        let response = try await send("PUT", "/repos/\(owner)/\(repo)/contents/\(encodedPath(path))", body: body)
        do {
            return try Self.decoder.decode(PutResult.self, from: response)
        } catch {
            throw GitHubError.decoding("提交结果")
        }
    }

    func fileSHA(owner: String, repo: String, path: String, ref: String?) async throws -> String? {
        let query = ref.map { [URLQueryItem(name: "ref", value: $0)] } ?? []
        guard let data = try? await send("GET", "/repos/\(owner)/\(repo)/contents/\(encodedPath(path))", query: query) else {
            return nil
        }
        struct FileMeta: Decodable { var sha: String }
        return (try? JSONDecoder().decode(FileMeta.self, from: data))?.sha
    }

    private func encodedPath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty { return "" }
        return trimmed
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
    }

    /// 空仓库没有任何提交，第一次写入时不能带 branch 参数
    func hasCommits(owner: String, repo: String) async throws -> Bool {
        do {
            _ = try await send("GET", "/repos/\(owner)/\(repo)/commits",
                               query: [URLQueryItem(name: "per_page", value: "1")])
            return true
        } catch GitHubError.http(409, _) {
            return false
        } catch GitHubError.http(404, _) {
            return false
        }
    }

    struct RepoAccess: Decodable {
        var permissions: Perms?
        struct Perms: Decodable {
            var push: Bool?
            var pull: Bool?
        }
    }

    /// 用「读一次仓库」实际验证这个令牌能不能写，而不是只看 scopes 字段。
    func repoAccess(owner: String, repo: String) async throws -> RepoAccess {
        let data = try await send("GET", "/repos/\(owner)/\(repo)")
        guard let access = try? JSONDecoder().decode(RepoAccess.self, from: data) else {
            throw GitHubError.decoding("仓库权限")
        }
        return access
    }

    // MARK: - 吊销（不需要鉴权）

    static func revoke(token: String) async throws {
        var req = URLRequest(url: URL(string: "https://api.github.com/credentials/revoke")!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["access_token": token])
        let (_, response): (Data, URLResponse)
        do {
            (_, response) = try await session.data(for: req)
        } catch {
            throw GitHubError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw GitHubError.network("没有收到响应")
        }
        // 404 表示这个令牌已经被删除了，对使用者来说等同于成功
        guard (200..<300).contains(http.statusCode) || http.statusCode == 404 else {
            throw GitHubError.http(http.statusCode, "吊销失败")
        }
    }
}

extension ISO8601DateFormatter {
    static let gitDesk: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static let gitDeskPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
}
