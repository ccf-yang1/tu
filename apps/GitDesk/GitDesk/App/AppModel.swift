import Foundation
import SwiftUI
import UIKit
import LocalAuthentication

/// 全局状态。UI 只读这里，落盘交给 Vault actor。
@MainActor
final class AppModel: ObservableObject {
    enum Phase {
        case launching
        case welcome
        case ready
    }

    @Published private(set) var phase: Phase = .launching
    @Published var data = VaultData()
    @Published var repos: [RepoSummary] = []
    @Published var isLoadingRepos = false
    @Published var hasLoadedRepos = false
    @Published var repoError: String?
    @Published var toast: String?
    @Published var busy: String?
    @Published var locked = false

    private var repoCache: [UUID: [RepoSummary]] = [:]
    private var clipboardTask: Task<Void, Never>?

    // MARK: - 派生状态

    var accounts: [Account] { data.accounts }

    var activeAccount: Account? {
        data.account(for: data.settings.activeAccountID)
    }

    var activeToken: TokenRecord? {
        guard let account = activeAccount else { return nil }
        return data.primaryToken(of: account.id)
    }

    var activeTokens: [TokenRecord] {
        guard let account = activeAccount else { return [] }
        return data.tokens(of: account.id).sorted { a, b in
            if a.isPrimary != b.isPrimary { return a.isPrimary }
            return a.label.localizedStandardCompare(b.label) == .orderedAscending
        }
    }

    var clientID: String { data.settings.clientID }

    // MARK: - 启动

    func bootstrap() async {
        do {
            let loaded = try await Vault.shared.load()
            data = loaded
            guard !loaded.accounts.isEmpty else {
                phase = .welcome
                return
            }
            if loaded.account(for: loaded.settings.activeAccountID) == nil {
                data.settings.activeAccountID = loaded.accounts.first?.id
            }
            phase = .ready
            if data.settings.requireUnlock {
                locked = true
            }
            await loadRepos()
        } catch {
            // 解不开的密文没有修复手段，直接回到欢迎页并说明原因
            phase = .welcome
            toast = error.localizedDescription
        }
    }

    func unlock() async {
        let context = LAContext()
        context.localizedCancelTitle = "取消"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // 设备没有设置密码，直接放行，避免把自己锁在外面
            locked = false
            return
        }
        let ok = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            context.evaluatePolicy(.deviceOwnerAuthentication,
                                   localizedReason: "解锁 GitDesk") { success, _ in
                cont.resume(returning: success)
            }
        }
        if ok { locked = false }
    }

    // MARK: - 登录

    func beginSignIn() async throws -> DeviceCode {
        guard !clientID.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DeviceFlowError.other("先填 OAuth Client ID")
        }
        return try await DeviceFlow.start(clientID: clientID.trimmingCharacters(in: .whitespaces))
    }

    /// 轮询直到授权完成。等待中不会抛错，只有失败/过期才抛。
    func completeSignIn(_ code: DeviceCode) async throws {
        let cid = clientID.trimmingCharacters(in: .whitespaces)
        let deadline = Date().addingTimeInterval(TimeInterval(max(60, code.expiresIn)))
        var interval = max(5, code.interval)

        while Date() < deadline {
            try Task.checkCancellation()
            do {
                let token = try await DeviceFlow.poll(clientID: cid, deviceCode: code.deviceCode)
                try await adopt(token: token, kind: .oauth, label: "账号授权")
                return
            } catch let error as DeviceFlowError {
                switch error {
                case .pending:
                    try await Task.sleep(nanoseconds: UInt64(interval) * 1_000_000_000)
                case .slowDown(let next):
                    interval = max(interval + 1, next)
                    try await Task.sleep(nanoseconds: UInt64(interval) * 1_000_000_000)
                default:
                    throw error
                }
            }
        }
        throw DeviceFlowError.expired
    }

    /// 备用路径：直接粘贴一个 token。
    func signInWithToken(_ raw: String) async throws {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw GitHubError.message("令牌是空的") }
        try await adopt(token: value, kind: .classic, label: "账号授权")
    }

    private func adopt(token value: String, kind: TokenKind, label: String) async throws {
        let user = try await GitHubAPI(token: value).user()
        let accountID = UUID()
        let tokenID = UUID()

        // 同一个 GitHub 账号重复登录时，替换旧记录而不是堆叠
        if let existing = data.accounts.first(where: { $0.login.caseInsensitiveCompare(user.login) == .orderedSame }) {
            data.tokens.removeAll { $0.accountID == existing.id }
            data.accounts.removeAll { $0.id == existing.id }
            repoCache[existing.id] = nil
        }

        var account = Account(id: accountID,
                              login: user.login,
                              name: user.name,
                              avatarURL: user.avatarURL,
                              tokenID: tokenID,
                              addedAt: Date())
        account.name = user.name
        let record = TokenRecord(id: tokenID,
                                 accountID: accountID,
                                 label: label,
                                 kind: kind,
                                 value: value,
                                 scopes: kind == .oauth ? DeviceFlow.scope : nil,
                                 lastUsedAt: Date(),
                                 isPrimary: true)
        data.accounts.append(account)
        data.tokens.append(record)
        data.settings.activeAccountID = accountID
        repoCache[accountID] = nil
        phase = .ready
        await persist()
        await loadRepos(force: true)
    }

    // MARK: - 账号

    func switchAccount(to id: UUID) async {
        guard data.settings.activeAccountID != id else { return }
        data.settings.activeAccountID = id
        await persist()
        if let cached = repoCache[id] {
            repos = cached
            hasLoadedRepos = true
            repoError = nil
        } else {
            repos = []
            hasLoadedRepos = false
            repoError = nil
        }
        await loadRepos()
    }

    func removeAccount(_ id: UUID) async {
        data.tokens.removeAll { $0.accountID == id }
        data.accounts.removeAll { $0.id == id }
        repoCache[id] = nil
        if data.settings.activeAccountID == id {
            data.settings.activeAccountID = data.accounts.first?.id
        }
        repos = []
        hasLoadedRepos = false
        repoError = nil
        if data.accounts.isEmpty {
            phase = .welcome
        }
        await persist()
        if phase == .ready { await loadRepos() }
    }

    // MARK: - 仓库

    func loadRepos(force: Bool = false) async {
        guard let account = activeAccount, let token = activeToken else { return }
        if isLoadingRepos { return }
        if hasLoadedRepos && !force && repoCache[account.id] != nil { return }

        isLoadingRepos = true
        repoError = nil
        do {
            let list = try await GitHubAPI(token: token.value).repos()
            repos = list
            repoCache[account.id] = list
            hasLoadedRepos = true
            data.tokens = data.tokens.map {
                $0.id == token.id ? withLastUsed($0) : $0
            }
        } catch {
            repoError = error.localizedDescription
        }
        isLoadingRepos = false
    }

    private func withLastUsed(_ token: TokenRecord) -> TokenRecord {
        var copy = token
        copy.lastUsedAt = Date()
        return copy
    }

    func createRepo(name: String, isPrivate: Bool, description: String?, autoInit: Bool) async throws -> RepoSummary {
        guard let token = activeToken else { throw GitHubError.message("没有可用的令牌") }
        let repo = try await GitHubAPI(token: token.value)
            .createRepo(name: name, isPrivate: isPrivate, description: description, autoInit: autoInit)
        if let account = activeAccount {
            repos.insert(repo, at: 0)
            repoCache[account.id] = repos
        }
        return repo
    }

    func api() throws -> GitHubAPI {
        guard let token = activeToken else { throw GitHubError.message("没有可用的令牌") }
        return GitHubAPI(token: token.value)
    }

    // MARK: - 令牌

    func saveToken(_ record: TokenRecord) async {
        data.tokens.append(record)
        await persist()
    }

    func deleteTokenLocally(_ id: UUID) async {
        data.tokens.removeAll { $0.id == id }
        await persist()
    }

    func revoke(_ token: TokenRecord) async throws {
        try await GitHubAPI.revoke(token: token.value)
        data.tokens.removeAll { $0.id == token.id }
        if token.isPrimary, let account = data.accounts.first(where: { $0.id == token.accountID }) {
            // 主令牌被吊销，这个账号就不能再用了
            data.accounts.removeAll { $0.id == account.id }
            data.tokens.removeAll { $0.accountID == account.id }
            if data.settings.activeAccountID == account.id {
                data.settings.activeAccountID = data.accounts.first?.id
            }
            if data.accounts.isEmpty { phase = .welcome }
            repos = []
            hasLoadedRepos = false
        }
        await persist()
    }

    func markTokenUsed(_ id: UUID) {
        if let index = data.tokens.firstIndex(where: { $0.id == id }) {
            data.tokens[index].lastUsedAt = Date()
        }
    }

    // MARK: - 设置

    func updateClientID(_ value: String) async {
        data.settings.clientID = value.trimmingCharacters(in: .whitespacesAndNewlines)
        await persist()
    }

    func setRequireUnlock(_ on: Bool) async {
        data.settings.requireUnlock = on
        await persist()
    }

    func setBlurInBackground(_ on: Bool) async {
        data.settings.blurInBackground = on
        await persist()
    }

    // MARK: - 剪贴板

    func copyToClipboard(_ text: String, seconds: Int = 60) {
        UIPasteboard.general.string = text
        clipboardTask?.cancel()
        clipboardTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if UIPasteboard.general.string == text {
                    UIPasteboard.general.string = ""
                }
                self?.toast = "剪贴板已自动清空"
            }
        }
    }

    // MARK: - 清理

    func clearAll() async {
        try? await Vault.shared.wipe()
        data = VaultData()
        repos = []
        repoCache = [:]
        hasLoadedRepos = false
        repoError = nil
        phase = .welcome
    }

    // MARK: - 持久化

    func persist() async {
        do {
            try await Vault.shared.save(data)
        } catch {
            toast = "保存失败：\(error.localizedDescription)"
        }
    }

    func show(_ message: String) {
        toast = message
    }
}
