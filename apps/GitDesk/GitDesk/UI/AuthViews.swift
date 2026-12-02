import SwiftUI

// MARK: - S01 欢迎 / 首次配置

struct WelcomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL

    @State private var clientID = ""
    @State private var code: DeviceCode?
    @State private var showPaste = false
    @State private var errorText: String?
    @State private var working = false

    private var trimmed: String { clientID.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x1C3A26), Color(hex: 0x12231A)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Color(hex: 0x2A5C34), lineWidth: 1))
                    .overlay(Image(systemName: "book.closed").font(.system(size: 28, weight: .light)).foregroundColor(Color(hex: 0x6FDC82)))
                    .frame(width: 64, height: 64)
                    .padding(.bottom, 22)

                Text("GitDesk")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(DS.text)

                Text("在一个地方管理你的 GitHub 账号、仓库和令牌。所有凭据只存在这台手机上。")
                    .font(.system(size: 13.5))
                    .foregroundColor(DS.text2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .padding(.bottom, 26)

                Text("OAuth Client ID")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text2)
                    .padding(.bottom, 8)

                HStack(spacing: 10) {
                    TextField("Ov23li…", text: $clientID)
                        .font(.system(size: 14, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .foregroundColor(DS.text)
                    if !trimmed.isEmpty {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(DS.accent)
                    }
                }
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .stroke(trimmed.isEmpty ? DS.line : Color(hex: 0x2A5C34), lineWidth: 1))

                Text("只需填一次。还没有的话，去创建一个 OAuth App，记得勾上 Enable Device Flow。")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                Button {
                    openURL(URL(string: "https://github.com/settings/applications/new")!)
                } label: {
                    HStack(spacing: 5) {
                        Text("去创建 OAuth App")
                        Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 12.5))
                    .foregroundColor(DS.link)
                }
                .padding(.top, 6)
                .padding(.bottom, 20)

                if let errorText {
                    Banner(kind: .error, icon: "exclamationmark.triangle", title: nil, message: errorText)
                        .padding(.bottom, 12)
                }

                Button {
                    start()
                } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(DS.accentInk) }
                        Text(working ? "正在向 GitHub 申请代码…" : "继续，去浏览器授权")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(trimmed.isEmpty || working)

                Button("或者直接粘贴一个 token") {
                    showPaste = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 15))
                .foregroundColor(DS.link)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text3)
                        .padding(.top, 1)
                    Text("只连接 api.github.com 与 github.com。不统计、不上报、不经过任何第三方服务器。")
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .background(DS.bg.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .sheet(item: $code) { item in
            DeviceCodeView(code: item)
        }
        .sheet(isPresented: $showPaste) {
            PasteTokenView()
        }
        .onAppear {
            if clientID.isEmpty { clientID = model.clientID }
        }
    }

    private func start() {
        working = true
        errorText = nil
        Task {
            do {
                await model.updateClientID(trimmed)
                let item = try await model.beginSignIn()
                code = item
            } catch {
                errorText = error.localizedDescription
            }
            working = false
        }
    }
}

// MARK: - S02 设备码授权

struct DeviceCodeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let code: DeviceCode

    @State private var now = Date()
    @State private var startedAt = Date()
    @State private var status = "等待你在浏览器中确认…"
    @State private var failure: String?

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var expiresAt: Date { startedAt.addingTimeInterval(TimeInterval(code.expiresIn)) }
    private var remaining: Int { max(0, Int(expiresAt.timeIntervalSince(now))) }
    private var remainingText: String {
        String(format: "%02d:%02d", remaining / 60, remaining % 60)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("授权 GitHub")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(DS.text)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(DS.accent)
                    }
                }
                .padding(.top, 8)

                Text("在浏览器里输入这 8 位代码")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(DS.text)
                Text("代码 15 分钟内有效。授权完成后回到 App，会自动继续。")
                    .font(.system(size: 12))
                    .foregroundColor(DS.text3)

                VStack(spacing: 12) {
                    Text(formattedCode)
                        .font(.system(size: 30, weight: .semibold, design: .monospaced))
                        .foregroundColor(DS.text)
                        .padding(.top, 6)
                    Text("授权后随时可在 GitHub 设置里撤销")
                        .font(.system(size: 12))
                        .foregroundColor(DS.text3)
                    Button {
                        model.copyToClipboard(code.userCode)
                        model.show("代码已复制")
                    } label: {
                        Label("复制代码", systemImage: "doc.on.doc")
                            .font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                    }
                    .buttonStyle(GhostButtonStyle())
                    .frame(maxWidth: 160)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DS.panel))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(DS.line, lineWidth: 1))

                Button {
                    if let url = URL(string: code.verificationURI) { openURL(url) }
                } label: {
                    Label("打开 github.com/login/device", systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(PrimaryButtonStyle())

                HStack(spacing: 10) {
                    if failure == nil {
                        ProgressView().tint(DS.accent).scaleEffect(0.85)
                    } else {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundColor(DS.danger)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure ?? status)
                            .font(.system(size: 13))
                            .foregroundColor(failure == nil ? DS.text : DS.danger)
                        if failure == nil {
                            Text("剩余 \(remainingText)，过期后需要重新发起")
                                .font(.system(size: 12))
                                .foregroundColor(DS.text3)
                        }
                    }
                    Spacer()
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.panel))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1))

                Button("取消授权") { dismiss() }
                    .buttonStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundColor(DS.text3)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 30)
        }
        .background(DS.bg.ignoresSafeArea())
        .presentationDragIndicator(.visible)
        .onReceive(timer) { now = $0 }
        .task {
            startedAt = Date()
            await poll()
        }
    }

    private var formattedCode: String {
        let raw = code.userCode
        if raw.count == 8 {
            return String(raw.prefix(4)) + " " + String(raw.suffix(4))
        }
        return raw
    }

    @MainActor
    private func poll() async {
        do {
            try await model.completeSignIn(code)
            dismiss()
        } catch is CancellationError {
            // 用户关掉了弹窗
        } catch {
            failure = error.localizedDescription
        }
    }
}

// MARK: - 备用：粘贴 token

struct PasteTokenView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var token = ""
    @State private var working = false
    @State private var errorText: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("粘贴 token")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(DS.text)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(DS.accent)
                    }
                }
                .padding(.top, 8)

                Text("适合不想创建 OAuth App 的情况。建议只给 repo 权限，用完可以随时在 GitHub 上删掉。")
                    .font(.system(size: 12.5))
                    .foregroundColor(DS.text3)
                    .fixedSize(horizontal: false, vertical: true)

                TextField("ghp_ 或 github_pat_ 开头", text: $token)
                    .font(.system(size: 13, design: .monospaced))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal, 14)
                    .frame(height: 50)
                    .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
                    .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))

                if let errorText {
                    Banner(kind: .error, icon: "exclamationmark.triangle", title: nil, message: errorText)
                }

                Button {
                    submit()
                } label: {
                    HStack(spacing: 8) {
                        if working { ProgressView().tint(DS.accentInk) }
                        Text(working ? "正在校验…" : "校验并保存")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)

                Text("令牌会加密后存在本机，不会同步到 iCloud。")
                    .font(.system(size: 11.5))
                    .foregroundColor(DS.text3)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
        }
        .background(DS.bg.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }

    private func submit() {
        working = true
        errorText = nil
        Task {
            do {
                try await model.signInWithToken(token)
                dismiss()
            } catch {
                errorText = error.localizedDescription
            }
            working = false
        }
    }
}
