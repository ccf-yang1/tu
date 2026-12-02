import SwiftUI

struct TokenRoute: Hashable {
    var id: UUID
}

struct TokenDraft: Hashable {
    var owner: String
    var repo: String
    var label: String
    var days: Int
    var write: Bool
    var workflows: Bool
}

// MARK: - S13 令牌列表

struct TokenListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showCreate = false

    /// 从设置里推进来时传 true：不要覆盖导航栏左侧的返回按钮
    var embedded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Banner(kind: .info,
                       icon: "checkmark.shield",
                       title: nil,
                       message: "全部令牌加密存于本机，不参与 iCloud 同步。复制后 60 秒自动清空剪贴板。")

                HStack {
                    Text("当前账号 · \(model.activeAccount?.login ?? "—")")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                    Spacer()
                    Text("\(model.activeTokens.count) 个")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                }
                .padding(.horizontal, 2)

                if model.activeTokens.isEmpty {
                    EmptyState(icon: "key",
                               title: "还没有令牌",
                               message: "为某个仓库单独签一个，权限只覆盖那一个仓库。",
                               actionTitle: "新建仓库级令牌") {
                        showCreate = true
                    }
                    .frame(height: 340)
                } else {
                    GroupCard {
                        ForEach(Array(model.activeTokens.enumerated()), id: \.element.id) { index, token in
                            if index > 0 { Hairline() }
                            NavigationLink(value: TokenRoute(id: token.id)) {
                                tokenRow(token)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text("令牌由 GitHub 网页签发，App 只负责保存、校验和吊销。「新建」会打开一个已经填好名称、资源所有者和权限的页面，仓库范围仍需你在网页里点一下。")
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)

                Button {
                    showCreate = true
                } label: {
                    Label("新建仓库级令牌", systemImage: "plus")
                }
                .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle("令牌")
        .toolbar {
            if !embedded {
                ToolbarItem(placement: .navigationBarLeading) {
                    AvatarView(login: model.activeAccount?.login ?? "?", size: 30)
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showCreate = true
                } label: {
                    Image(systemName: "plus").font(.system(size: 17, weight: .medium))
                }
            }
        }
        .navigationDestination(for: TokenRoute.self) { route in
            TokenDetailView(tokenID: route.id)
        }
        .navigationDestination(isPresented: $showCreate) {
            TokenCreateView()
        }
    }

    private func tokenRow(_ token: TokenRecord) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "key")
                .font(.system(size: 15))
                .foregroundColor(token.isPrimary ? DS.accent : (token.isExpired ? DS.danger : Color(hex: 0x8FB4E0)))
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(token.label)
                    .font(.system(size: 14))
                    .foregroundColor(DS.text)
                Text(detail(for: token))
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(token.expiryText)
                .font(.system(size: 11.5))
                .foregroundColor(expiryColor(token))
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DS.text3)
        }
        .padding(.horizontal, 15)
        .frame(height: 58)
        .contentShape(Rectangle())
    }

    private func detail(for token: TokenRecord) -> String {
        var parts: [String] = []
        parts.append(token.isPrimary ? token.kind.label : (token.repoScope ?? token.kind.label))
        if let scopes = token.scopes, !scopes.isEmpty { parts.append(scopes) }
        return parts.joined(separator: " · ")
    }

    private func expiryColor(_ token: TokenRecord) -> Color {
        if token.isExpired { return DS.danger }
        if let days = token.daysLeft, days <= 7 { return DS.warn }
        return DS.text3
    }
}

// MARK: - S14 新建令牌 · 选范围

struct TokenCreateView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL

    @State private var selected: RepoSummary?
    @State private var label = ""
    @State private var write = true
    @State private var workflows = false
    @State private var days = 90
    @State private var goPaste = false
    @State private var draft: TokenDraft?
    @State private var error: String?

    private let expiryOptions = [30, 90, 365]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                progress(1)

                Text("仓库")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text2)

                Menu {
                    ForEach(model.repos) { repo in
                        Button(repo.fullName) { select(repo) }
                    }
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "book.closed")
                            .font(.system(size: 13))
                            .foregroundColor(DS.text2)
                        Text(selected?.fullName ?? "选择一个仓库")
                            .font(.system(size: 14))
                            .foregroundColor(selected == nil ? DS.text3 : DS.text)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(DS.text3)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                    .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
                }

                if model.repos.isEmpty {
                    Banner(kind: .warn,
                           icon: "exclamationmark.triangle",
                           title: nil,
                           message: "仓库列表还没加载。先去「仓库」页拉一次，或者稍等。")
                }

                Text("权限")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text2)
                    .padding(.top, 4)

                GroupCard {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Contents").font(.system(size: 14)).foregroundColor(DS.text)
                            Text("读写文件").font(.system(size: 11.5)).foregroundColor(DS.text3)
                        }
                        Spacer()
                        Picker("", selection: $write) {
                            Text("读").tag(false)
                            Text("写").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 110)
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 11)

                    Hairline()

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Metadata").font(.system(size: 14)).foregroundColor(DS.text)
                            Text("读取仓库信息").font(.system(size: 11.5)).foregroundColor(DS.text3)
                        }
                        Spacer()
                        Text("只读（必需）")
                            .font(.system(size: 12.5))
                            .foregroundColor(DS.text3)
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 13)

                    Hairline()

                    ToggleRow(icon: nil,
                              title: "Workflows",
                              subtitle: "要改 .github/workflows 才需要",
                              isOn: $workflows)
                }

                Text("有效期")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text2)
                    .padding(.top, 4)

                HStack(spacing: 7) {
                    ForEach(expiryOptions, id: \.self) { option in
                        FilterChip(title: "\(option) 天", selected: days == option) { days = option }
                    }
                    Spacer(minLength: 0)
                }

                Text("备注名")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text2)
                    .padding(.top, 4)

                TextField("例如：tu 部署", text: $label)
                    .font(.system(size: 14))
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                    .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

                if let error {
                    Banner(kind: .error, icon: "xmark.octagon", title: nil, message: error)
                }

                Button {
                    generate()
                } label: {
                    Label("生成预填链接并打开", systemImage: "link")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selected == nil)
                .padding(.top, 6)

                Text("GitHub 不允许程序创建令牌，这一步只能你点一下 Generate。")
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle("新建令牌")
        .toolbar(.hidden, for: .tabBar)
        .navigationDestination(isPresented: $goPaste) {
            if let draft {
                TokenPasteView(draft: draft)
            }
        }
        .task {
            if model.repos.isEmpty { await model.loadRepos() }
        }
    }

    private func progress(_ step: Int) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(DS.accent).frame(height: 3)
            Capsule().fill(step >= 2 ? DS.accent : Color(hex: 0x2A3242)).frame(height: 3)
        }
    }

    private func select(_ repo: RepoSummary) {
        selected = repo
        if label.isEmpty {
            label = "\(repo.name) 部署"
        }
    }

    private func generate() {
        guard let repo = selected else { return }
        error = nil
        let name = label.isEmpty ? "\(repo.name) token" : label
        var comps = URLComponents(string: "https://github.com/settings/personal-access-tokens/new")!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "description", value: "GitDesk · 仅用于 \(repo.fullName)"),
            URLQueryItem(name: "target_name", value: repo.owner),
            URLQueryItem(name: "expires_in", value: String(days)),
            URLQueryItem(name: "contents", value: write ? "write" : "read"),
        ]
        if workflows { items.append(URLQueryItem(name: "workflows", value: "write")) }
        comps.queryItems = items
        guard let url = comps.url else {
            error = "链接构造失败"
            return
        }
        draft = TokenDraft(owner: repo.owner,
                           repo: repo.name,
                           label: name,
                           days: days,
                           write: write,
                           workflows: workflows)
        openURL(url)
        goPaste = true
    }
}

// MARK: - S15 粘贴校验

struct TokenPasteView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let draft: TokenDraft

    @State private var token = ""
    @State private var checking = false
    @State private var saving = false
    @State private var result: CheckResult?
    @State private var error: String?

    struct CheckResult {
        var login: String
        var canRead: Bool
        var canPush: Bool
    }

    private var tokenLooksValid: Bool {
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > 20
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Capsule().fill(DS.accent).frame(height: 3)
                    Capsule().fill(DS.accent).frame(height: 3)
                }

                Banner(kind: .info,
                       icon: "arrow.up.forward.app",
                       title: nil,
                       message: "浏览器里点完 Generate token 后，复制那串 github_pat_… 贴到下面。页面可以先不关。")

                Text("令牌")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text2)

                HStack(spacing: 10) {
                    TextField("github_pat_…", text: $token)
                        .font(.system(size: 12.5, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .foregroundColor(DS.text)
                    if checking {
                        ProgressView().scaleEffect(0.7)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

                if let result {
                    GroupCard {
                        checkRow("身份", value: result.login, ok: true)
                        Hairline()
                        checkRow("可读目标仓库", value: "\(draft.owner)/\(draft.repo)", ok: result.canRead)
                        Hairline()
                        checkRow("可写（Contents）", value: result.canPush ? "是" : "否", ok: result.canPush)
                        Hairline()
                        checkRow("有效期", value: "\(draft.days) 天", ok: true)
                    }

                    if let current = model.activeAccount?.login, result.login != current {
                        Banner(kind: .warn,
                               icon: "person.crop.circle.badge.exclamationmark",
                               title: "令牌不属于当前账号",
                               message: "这串令牌属于 \(result.login)，不是 \(current)。保存后它仍会挂在当前账号下，建议先切号再新建。")
                    }

                    if !result.canPush {
                        Banner(kind: .error,
                               icon: "exclamationmark.triangle",
                               title: "这个令牌不能写",
                               message: "上传会失败。回到网页把 Contents 改成 Read and write，再重新生成。只读令牌仍然可以保存，用来浏览。")
                    }
                }

                if let error {
                    Banner(kind: .error, icon: "xmark.octagon", title: nil, message: error)
                }

                Button {
                    verify()
                } label: {
                    HStack(spacing: 8) {
                        if checking { ProgressView().tint(DS.link) }
                        Text(checking ? "正在校验…" : "校验这个令牌")
                    }
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(!tokenLooksValid || checking)

                Button {
                    save()
                } label: {
                    Text(result?.canPush == true ? "保存到本机" : "保存（只读）")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(result == nil || saving)

                Button("重新校验") {
                    result = nil
                    verify()
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundColor(DS.text3)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle("粘贴令牌")
        .toolbar(.hidden, for: .tabBar)
    }

    private func checkRow(_ title: String, value: String, ok: Bool) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(ok ? DS.accent : DS.danger)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 13.5))
                .foregroundColor(ok ? DS.text : Color(hex: 0xFFB3AD))
            Spacer()
            Text(value)
                .font(.system(size: 12.5))
                .foregroundColor(ok ? DS.text2 : Color(hex: 0xFF9A92))
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
    }

    @MainActor
    private func verify() {
        checking = true
        error = nil
        result = nil
        Task {
            do {
                let api = GitHubAPI(token: token.trimmingCharacters(in: .whitespacesAndNewlines))
                let user = try await api.user()
                let access = try await api.repoAccess(owner: draft.owner, repo: draft.repo)
                result = CheckResult(login: user.login,
                                     canRead: access.permissions?.pull ?? true,
                                     canPush: access.permissions?.push ?? false)
            } catch {
                self.error = error.localizedDescription
            }
            checking = false
        }
    }

    private func save() {
        guard let result, let account = model.activeAccount else { return }
        saving = true
        let record = TokenRecord(accountID: account.id,
                                 label: draft.label,
                                 kind: .fineGrained,
                                 value: token.trimmingCharacters(in: .whitespacesAndNewlines),
                                 scopes: draft.write ? "contents:write" : "contents:read",
                                 repoScope: "\(draft.owner)/\(draft.repo)",
                                 expiresAt: Calendar.current.date(byAdding: .day, value: draft.days, to: Date()),
                                 lastUsedAt: nil,
                                 isPrimary: false)
        Task {
            await model.saveToken(record)
            saving = false
            dismiss()
            model.show("令牌已保存 · \(result.login)")
        }
    }
}

// MARK: - S17 令牌详情

struct TokenDetailView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let tokenID: UUID

    @State private var confirmRevoke = false
    @State private var revoking = false
    @State private var error: String?

    private var token: TokenRecord? {
        model.data.tokens.first { $0.id == tokenID }
    }

    var body: some View {
        ScrollView {
            if let token {
                VStack(alignment: .leading, spacing: 14) {
                    header(token)

                    Button {
                        model.copyToClipboard(token.value)
                        model.show("已复制，60 秒后自动清空")
                    } label: {
                        HStack(spacing: 10) {
                            Text(mask(token.value))
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundColor(DS.text2)
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 14))
                                .foregroundColor(DS.text2)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(hex: 0x0D1117)))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(DS.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    GroupCard {
                        KVRow(icon: "book.closed", title: "作用范围", subtitle: nil) {
                            Text(token.repoScope ?? "全部仓库")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(DS.text2)
                        }
                        Hairline()
                        KVRow(icon: "key", title: "权限", subtitle: nil) {
                            Text(token.scopes ?? token.kind.label)
                                .font(.system(size: 12.5))
                                .foregroundColor(DS.text2)
                        }
                        Hairline()
                        KVRow(icon: "clock", title: "过期时间", subtitle: nil) {
                            Text(token.expiresAt.map { "\(Fmt.day($0)) · \(token.expiryText)" } ?? "不过期")
                                .font(.system(size: 12.5))
                                .foregroundColor(token.isExpired ? DS.danger : DS.text2)
                        }
                        Hairline()
                        KVRow(icon: "checkmark.shield", title: "最近使用", subtitle: nil) {
                            Text(Fmt.relative(token.lastUsedAt))
                                .font(.system(size: 12.5))
                                .foregroundColor(DS.text2)
                        }
                    }

                    Banner(kind: .info,
                           icon: "checkmark.shield",
                           title: nil,
                           message: "本机只保存密文，不参与 iCloud 同步。复制后 60 秒自动清空剪贴板。")

                    if let error {
                        Banner(kind: .error, icon: "xmark.octagon", title: nil, message: error)
                    }

                    Button {
                        confirmRevoke = true
                    } label: {
                        HStack(spacing: 8) {
                            if revoking { ProgressView().scaleEffect(0.8) }
                            Text("吊销这个令牌")
                        }
                    }
                    .buttonStyle(DangerOutlineButtonStyle())
                    .disabled(revoking)

                    Text("吊销不可恢复，GitHub 会发通知邮件")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 26)
            } else {
                EmptyState(icon: "key.slash", title: "令牌已被删除", message: "回到列表看看", actionTitle: nil, action: nil)
            }
        }
        .background(DS.bg.ignoresSafeArea())
        .navTitle(token?.label ?? "令牌")
        .toolbar(.hidden, for: .tabBar)
        .confirmationDialog("吊销「\(token?.label ?? "")」？",
                            isPresented: $confirmRevoke,
                            titleVisibility: .visible) {
            Button("吊销令牌", role: .destructive) { revoke() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("立即失效、无法恢复。如果这个令牌还配在别的设备或脚本上，那边会立刻开始报 401。")
        }
    }

    private func header(_ token: TokenRecord) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "key")
                .font(.system(size: 18))
                .foregroundColor(token.isExpired ? DS.danger : DS.accent)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0x16241B)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0x2A5C34), lineWidth: 1))

            VStack(alignment: .leading, spacing: 2) {
                Text(token.label)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(DS.text)
                Text("\(token.kind.label) · 属于 \(model.activeAccount?.login ?? "—")")
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
            }
            Spacer(minLength: 0)
            Pill(text: token.isExpired ? "已过期" : "有效",
                 tint: token.isExpired ? DS.danger : Color(hex: 0x7EE08A),
                 background: token.isExpired ? Color(hex: 0x2A1413) : Color(hex: 0x12291A),
                 border: token.isExpired ? Color(hex: 0x4A2422) : Color(hex: 0x2A5C34))
        }
    }

    private func mask(_ value: String) -> String {
        guard value.count > 18 else { return value }
        return String(value.prefix(14)) + "••••••" + String(value.suffix(4))
    }

    private func revoke() {
        guard let token else { return }
        revoking = true
        error = nil
        Task {
            do {
                try await model.revoke(token)
                revoking = false
                dismiss()
                model.show("令牌已吊销")
            } catch {
                revoking = false
                self.error = error.localizedDescription
            }
        }
    }
}
