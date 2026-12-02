import Foundation

// MARK: - 本地模型（会加密落盘）

struct Account: Codable, Identifiable, Hashable {
    var id: UUID
    var login: String
    var name: String?
    var avatarURL: String?
    var tokenID: UUID
    var addedAt: Date

    var displayName: String {
        if let name, !name.isEmpty { return name }
        return login
    }
}

enum TokenKind: String, Codable {
    case oauth
    case fineGrained
    case classic

    var label: String {
        switch self {
        case .oauth: return "账号授权"
        case .fineGrained: return "细粒度"
        case .classic: return "classic"
        }
    }
}

struct TokenRecord: Codable, Identifiable, Hashable {
    var id: UUID
    var accountID: UUID
    var label: String
    var kind: TokenKind
    var value: String
    var scopes: String?
    var repoScope: String?
    var expiresAt: Date?
    var lastUsedAt: Date?
    var isPrimary: Bool

    init(id: UUID = UUID(),
         accountID: UUID,
         label: String,
         kind: TokenKind,
         value: String,
         scopes: String? = nil,
         repoScope: String? = nil,
         expiresAt: Date? = nil,
         lastUsedAt: Date? = nil,
         isPrimary: Bool = false) {
        self.id = id
        self.accountID = accountID
        self.label = label
        self.kind = kind
        self.value = value
        self.scopes = scopes
        self.repoScope = repoScope
        self.expiresAt = expiresAt
        self.lastUsedAt = lastUsedAt
        self.isPrimary = isPrimary
    }

    var daysLeft: Int? {
        guard let expiresAt else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: expiresAt).day
    }

    var expiryText: String {
        guard let daysLeft else { return "不过期" }
        if daysLeft < 0 { return "已过期" }
        if daysLeft == 0 { return "今天过期" }
        return "\(daysLeft) 天后过期"
    }

    var isExpired: Bool {
        guard let expiresAt else { return false }
        return expiresAt < Date()
    }
}

struct Settings: Codable {
    var clientID: String = ""
    var activeAccountID: UUID?
    var requireUnlock: Bool = false
    var blurInBackground: Bool = true
}

struct VaultData: Codable {
    var version: Int = 1
    var accounts: [Account] = []
    var tokens: [TokenRecord] = []
    var settings: Settings = Settings()

    func account(for id: UUID?) -> Account? {
        guard let id else { return nil }
        return accounts.first { $0.id == id }
    }

    func primaryToken(of accountID: UUID) -> TokenRecord? {
        tokens.first { $0.accountID == accountID && $0.isPrimary }
    }

    func tokens(of accountID: UUID) -> [TokenRecord] {
        tokens.filter { $0.accountID == accountID }
    }
}

// MARK: - GitHub 返回模型（不落盘）

struct GHUser: Decodable {
    var id: Int
    var login: String
    var name: String?
    var avatarURL: String?

    enum CodingKeys: String, CodingKey {
        case id, login, name
        case avatarURL = "avatar_url"
    }
}

struct RepoSummary: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    var fullName: String
    var owner: String
    var isPrivate: Bool
    var desc: String?
    var language: String?
    var pushedAt: Date?
    var defaultBranch: String

    enum CodingKeys: String, CodingKey {
        case id, name, owner
        case fullName = "full_name"
        case isPrivate = "private"
        case desc = "description"
        case language
        case pushedAt = "pushed_at"
        case defaultBranch = "default_branch"
    }

    struct Owner: Codable {
        var login: String
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        fullName = try c.decode(String.self, forKey: .fullName)
        owner = try c.decode(Owner.self, forKey: .owner).login
        isPrivate = (try? c.decode(Bool.self, forKey: .isPrivate)) ?? false
        desc = try? c.decode(String.self, forKey: .desc)
        language = try? c.decode(String.self, forKey: .language)
        pushedAt = try? c.decode(Date.self, forKey: .pushedAt)
        defaultBranch = (try? c.decode(String.self, forKey: .defaultBranch)) ?? "main"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(fullName, forKey: .fullName)
        try c.encode(Owner(login: owner), forKey: .owner)
        try c.encode(isPrivate, forKey: .isPrivate)
        try c.encodeIfPresent(desc, forKey: .desc)
        try c.encodeIfPresent(language, forKey: .language)
        try c.encodeIfPresent(pushedAt, forKey: .pushedAt)
        try c.encode(defaultBranch, forKey: .defaultBranch)
    }

    var shortName: String { fullName }
}

struct RepoEntry: Codable, Identifiable, Hashable {
    var name: String
    var path: String
    var type: String      // "file" | "dir" | "symlink" | "submodule"
    var size: Int
    var sha: String

    var id: String { path }
    var isDirectory: Bool { type == "dir" }
}

struct CommitInfo: Decodable {
    var sha: String
    var commit: Commit
    var author: Author?

    struct Commit: Decodable {
        var message: String
        var author: Author?
    }

    struct Author: Decodable {
        var name: String?
        var date: Date?
    }

    var shortSHA: String { String(sha.prefix(7)) }
    var firstLine: String {
        commit.message
            .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""
    }
}

struct CreatedRepo: Decodable {
    var fullName: String
    var defaultBranch: String?

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case defaultBranch = "default_branch"
    }
}

// MARK: - 设备码

struct DeviceCode: Identifiable {
    var id: String { deviceCode }
    var deviceCode: String
    var userCode: String
    var verificationURI: String
    var expiresIn: Int
    var interval: Int
}

// MARK: - 错误

enum VaultError: LocalizedError {
    case keychain(String)
    case crypto
    case corrupted
    case io(String)

    var errorDescription: String? {
        switch self {
        case .keychain(let m): return "钥匙串不可用：\(m)"
        case .crypto: return "本地数据解密失败，可能被改动过"
        case .corrupted: return "本地数据已损坏"
        case .io(let m): return "读写失败：\(m)"
        }
    }
}

enum GitHubError: LocalizedError {
    case network(String)
    case http(Int, String)
    case decoding(String)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .network(let m): return m
        case .http(let code, let m):
            switch code {
            case 401: return "令牌无效或已过期（401）。\(m)"
            case 403: return "没有权限或触发了限制（403）。\(m)"
            case 404: return "找不到内容（404）。\(m)"
            case 409: return "仓库是空的，先提交一次再试（409）"
            case 422: return "GitHub 拒绝了这次请求（422）。\(m)"
            default: return "GitHub 返回 \(code)。\(m)"
            }
        case .decoding(let m): return "解析返回失败：\(m)"
        case .message(let m): return m
        }
    }
}

enum DeviceFlowError: LocalizedError {
    case pending
    case slowDown(Int)
    case expired
    case denied
    case other(String)

    var errorDescription: String? {
        switch self {
        case .pending: return "等待你在浏览器中确认"
        case .slowDown(let s): return "请求过快，\(s) 秒后重试"
        case .expired: return "代码已过期，请重新生成"
        case .denied: return "你在浏览器里取消了授权"
        case .other(let m): return m
        }
    }
}
