import SwiftUI

// MARK: - S11 新建仓库

struct NewRepoView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var isPrivate = true
    @State private var summary = ""
    @State private var autoInit = true
    @State private var creating = false
    @State private var error: String?

    private var normalized: String { Fmt.normalizedRepoName(name) }
    private var issue: String? { Fmt.repoNameIssue(name) }
    private var canCreate: Bool { issue == nil && !normalized.isEmpty && !creating }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("仓库名")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)

                    TextField("my-new-repo", text: $name)
                        .font(.system(size: 14, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                            .stroke(issue == nil ? DS.line : Color(hex: 0x7A3030), lineWidth: 1))

                    if let issue {
                        Text(issue)
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: 0xFF9A92))
                    }

                    if !normalized.isEmpty {
                        Text("将创建于 \(model.activeAccount?.login ?? "—")/\(normalized)（已自动转换）")
                            .font(.system(size: 11.5))
                            .foregroundColor(DS.text3)
                    }

                    Text("可见性")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)
                        .padding(.top, 6)

                    Picker("", selection: $isPrivate) {
                        Text("私有").tag(true)
                        Text("公开").tag(false)
                    }
                    .pickerStyle(.segmented)

                    Text(isPrivate ? "只有你和被邀请的人能看到" : "任何人都能看到这个仓库")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)

                    Text("描述（可选）")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text2)
                        .padding(.top, 6)

                    TextField("一句话说明这个仓库干什么", text: $summary)
                        .font(.system(size: 14))
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

                    GroupCard {
                        ToggleRow(icon: nil,
                                  title: "初始化 README",
                                  subtitle: "空仓库没法直接传文件，建议打开",
                                  isOn: $autoInit)
                    }
                    .padding(.top, 8)

                    Banner(kind: .info,
                           icon: "checkmark.shield",
                           title: nil,
                           message: "创建会立即生效。私有仓库同样受 GitHub 免费额度限制。")

                    if let error {
                        Banner(kind: .error, icon: "xmark.octagon", title: nil, message: error)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 30)
            }
            .background(DS.bg.ignoresSafeArea())
            .navTitle("新建仓库")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        create()
                    } label: {
                        if creating {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Text("创建").fontWeight(.semibold)
                        }
                    }
                    .disabled(!canCreate)
                }
            }
        }
        .tint(DS.accent)
    }

    private func create() {
        creating = true
        error = nil
        Task {
            do {
                _ = try await model.createRepo(name: normalized,
                                               isPrivate: isPrivate,
                                               description: summary.isEmpty ? nil : summary,
                                               autoInit: autoInit)
                creating = false
                dismiss()
                model.show("仓库已创建")
            } catch {
                creating = false
                self.error = error.localizedDescription
            }
        }
    }
}

// MARK: - S12 账号面板

struct AccountSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var device: DeviceCode?
    @State private var starting = false
    @State private var error: String?
    @State private var confirmRemove = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Capsule()
                    .fill(Color(hex: 0x3C465A))
                    .frame(width: 38, height: 5)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 6)

                Text("账号")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(DS.text)

                Text("切换后，所有请求立即改用这个账号的令牌。当前页面会重新加载。")
                    .font(.system(size: 12.5))
                    .foregroundColor(DS.text2)
                    .fixedSize(horizontal: false, vertical: true)

                GroupCard {
                    ForEach(Array(model.accounts.enumerated()), id: \.element.id) { index, account in
                        if index > 0 { Hairline() }
                        Button {
                            Task {
                                await model.switchAccount(to: account.id)
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 12) {
                                AvatarView(login: account.login, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(account.login)
                                        .font(.system(size: 14))
                                        .foregroundColor(DS.text)
                                    Text(subtitle(for: account))
                                        .font(.system(size: 11.5))
                                        .foregroundColor(account.id == model.activeAccount?.id ? DS.text3 : DS.text3)
                                }
                                Spacer(minLength: 8)
                                if account.id == model.activeAccount?.id {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(DS.accent)
                                } else if isTokenExpired(account) {
                                    Image(systemName: "exclamationmark.circle")
                                        .font(.system(size: 14))
                                        .foregroundColor(DS.warn)
                                }
                            }
                            .padding(.horizontal, 15)
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Button {
                    addAccount()
                } label: {
                    HStack(spacing: 7) {
                        if starting { ProgressView().tint(DS.link).scaleEffect(0.8) }
                        Image(systemName: "plus")
                        Text("添加账号")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(DS.link)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel2))
                    .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(starting)

                if let error {
                    Banner(kind: .error, icon: "xmark.octagon", title: nil, message: error)
                }

                if model.accounts.count > 1 || model.activeAccount != nil {
                    Button {
                        confirmRemove = true
                    } label: {
                        Text("移除当前账号")
                    }
                    .buttonStyle(DangerOutlineButtonStyle())
                }

                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .background(DS.bg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .sheet(item: $device) { code in
            DeviceCodeView(code: code)
        }
        .confirmationDialog("移除 \(model.activeAccount?.login ?? "")？",
                            isPresented: $confirmRemove,
                            titleVisibility: .visible) {
            Button("移除账号", role: .destructive) {
                if let id = model.activeAccount?.id {
                    Task { await model.removeAccount(id) }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只会删掉本机保存的令牌，GitHub 上的授权仍然有效，记得去设置里撤销。")
        }
    }

    private func subtitle(for account: Account) -> String {
        if account.id == model.activeAccount?.id { return "当前账号" }
        if isTokenExpired(account) { return "令牌已过期 · 需要重新登录" }
        return "点一下切换到 \(account.login)"
    }

    private func isTokenExpired(_ account: Account) -> Bool {
        guard let token = model.data.primaryToken(of: account.id) else { return true }
        return token.isExpired
    }

    private func addAccount() {
        starting = true
        error = nil
        Task {
            do {
                let code = try await model.beginSignIn()
                device = code
            } catch {
                self.error = error.localizedDescription
            }
            starting = false
        }
    }
}
