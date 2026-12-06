import SwiftUI

// MARK: - 大模型 API 配置

struct AIConfigView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var draft: AIConfig = .fallback
    @State private var showToken = false
    @State private var testing = false
    @State private var testResult: String?
    @State private var testOK = false
    @State private var saved = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                intro

                fieldGroup
                countRow

                HStack(spacing: 9) {
                    GhostButton(title: testing ? "测试中…" : "测试连接", icon: "bolt.horizontal") {
                        test()
                    }
                    .disabled(testing)
                }

                PrimaryButton(title: saved ? "已保存" : "保存配置", icon: "checkmark") {
                    model.saveAIConfig(draft)
                    saved = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        dismiss()
                    }
                }

                if let testResult {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: testOK ? "checkmark.circle" : "exclamationmark.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(testOK ? Color(hex: 0x3F7A4F) : DS.danger)
                            .padding(.top, 1)
                        Text(testResult)
                            .font(.system(size: 11))
                            .foregroundStyle(testOK ? Color(hex: 0x3F5F46) : DS.danger)
                            .lineSpacing(3)
                        Spacer(minLength: 0)
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(testOK ? Color(hex: 0xEDF3EE) : DS.dangerSoft)
                    )
                }

                note
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("大模型 API 配置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { draft = model.aiConfig }
    }

    private var intro: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 13))
                .foregroundStyle(DS.accent)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text("默认接 MiniMax M3.1-Flash，只要填 Token")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text("在 platform.minimaxi.com 的「账户管理 → 接口密钥」里创建一个 API Key，粘到下面即可。地址填到 /v1 就行，走 OpenAI 兼容的 chat/completions；也可以换成任何 OpenAI 兼容的接口。")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(3)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.accentSoft)
        )
    }

    private var fieldGroup: some View {
        VStack(spacing: 0) {
            addressRow
            divider
            fieldRow(label: "模型", placeholder: "MiniMax-M3.1-Flash", text: $draft.model)
            divider
            tokenRow
            divider
            fieldRow(label: "GroupId（旧接口才要）", placeholder: "可留空", text: $draft.groupId)
        }
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1))
    }

    private var addressRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("接口地址")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink3)
                Spacer(minLength: 0)
                Button {
                    draft.baseURL = AIEndpoint.defaultBase
                } label: {
                    Text("用默认")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.accent)
                }
                .buttonStyle(.plain)
            }
            TextField("https://api.minimaxi.com/v1", text: $draft.baseURL)
                .font(.system(size: 13))
                .foregroundStyle(DS.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            if let problem = AIEndpoint.resolve(draft.baseURL).problem {
                Text(problem)
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.danger)
                    .lineLimit(2)
            } else {
                Text("实际请求：" + AIEndpoint.resolve(draft.baseURL).display)
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
    }

    private func fieldRow(label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(DS.ink3)
            TextField(placeholder, text: text)
                .font(.system(size: 13))
                .foregroundStyle(DS.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
    }

    private var tokenRow: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("API Token")
                .font(.system(size: 10))
                .foregroundStyle(DS.ink3)
            HStack(spacing: 6) {
                if showToken {
                    TextField("粘贴 API Key", text: $draft.token)
                        .font(.system(size: 13))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField("粘贴 API Key", text: $draft.token)
                        .font(.system(size: 13))
                }
                Button {
                    showToken.toggle()
                } label: {
                    Image(systemName: showToken ? "eye.slash" : "eye")
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
    }

    private var divider: some View {
        Divider().overlay(DS.line).padding(.leading, 13)
    }

    private var countRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("每次生成几个名字")
                .font(.system(size: 11))
                .foregroundStyle(DS.ink3)
            HStack(spacing: 6) {
                ForEach([4, 6, 8], id: \.self) { n in
                    Button {
                        draft.count = n
                    } label: {
                        Text("\(n) 个")
                            .font(.system(size: 12.5, weight: draft.count == n ? .semibold : .regular))
                            .foregroundStyle(draft.count == n ? .white : DS.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(draft.count == n ? DS.accent : DS.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(draft.count == n ? DS.accent : DS.line2, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(DS.line).padding(.vertical, 3)

            HStack(spacing: 6) {
                Text("请求超时")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                Spacer(minLength: 0)
                Text("模型越慢越要放宽，最长 10 分钟")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                ForEach(AIConfig.timeoutOptions, id: \.self) { t in
                    Button {
                        draft.timeout = t
                    } label: {
                        Text(t >= 60 ? "\(t / 60) 分" : "\(t) 秒")
                            .font(.system(size: 12, weight: draft.timeout == t ? .semibold : .regular))
                            .foregroundStyle(draft.timeout == t ? .white : DS.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(draft.timeout == t ? DS.accent : DS.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(draft.timeout == t ? DS.accent : DS.line2, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card(padding: 13)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("说明")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.ink2)
            Text("· 地址写到 /v1 即可，App 会自动请求 /v1/chat/completions；填完整路径也认。\n· 必须是 https:// 开头（系统不允许明文 http），误填 http 会自动按 https 处理。\n· Token 只存在这台手机上（UserDefaults），不会上传到任何第三方；取名时才把「这一刻的八字 + 提示词」发给这个接口。\n· 返回 401 多半是 Token 错了；404 多为地址或模型名不对。\n· 超时默认 3 分钟：M3.1-Flash 思考档位高时会久一点，等不及可调到 5 或 10 分钟，或把模型换成 MiniMax-M3。等待时别锁屏、别切后台，系统会挂起请求。\n· 国内站连不上时，可把地址换成国际站 https://api.minimax.io/v1。")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private func test() {
        if let problem = AIEndpoint.resolve(draft.baseURL).problem {
            testOK = false
            testResult = problem
            return
        }
        model.saveAIConfig(draft)
        testing = true
        testResult = nil
        Task {
            do {
                let reply = try await AIService.ping(config: draft)
                testOK = true
                testResult = "连接成功，模型回了：\(reply)"
            } catch {
                testOK = false
                testResult = AIErrorText.friendly(error)
            }
            testing = false
        }
    }
}

// MARK: - 提示词模版

struct AIPromptView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var saved = false
    @State private var showReset = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "text.badge.checkmark")
                            .font(.system(size: 13))
                            .foregroundStyle(DS.gold)
                            .padding(.top, 1)
                        Text("每次取名时，双花括号里的内容会被替换成这一刻的真实数据。姓也可以直接在提示词里改，但更推荐在名字库顶部改姓氏，全局生效。")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: 0x7A6242))
                            .lineSpacing(3)
                        Spacer(minLength: 0)
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0xFBF7EE))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: 0xEFE4D2), lineWidth: 1)
                    )

                    placeholderTable

                    HStack {
                        Text("提示词")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.ink3)
                        Spacer()
                        Text("\(text.count) 字")
                            .font(.system(size: 10))
                            .foregroundStyle(DS.ink3)
                    }
                    .padding(.horizontal, 2)

                    TextEditor(text: $text)
                        .font(.system(size: 12.5))
                        .foregroundStyle(DS.ink)
                        .lineSpacing(4)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 460)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous).fill(DS.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(DS.line, lineWidth: 1)
                        )

                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 26)
            }
        }
        .background(DS.bg)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 9) {
                GhostButton(title: "恢复默认", icon: "arrow.counterclockwise") {
                    showReset = true
                }
                PrimaryButton(title: saved ? "已保存" : "保存提示词", icon: "checkmark") {
                    model.savePrompt(text)
                    saved = true
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .background(DS.bg.opacity(0.97))
        }
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("提示词模版")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { text = model.aiPrompt }
        .alert("恢复默认提示词？", isPresented: $showReset) {
            Button("取消", role: .cancel) {}
            Button("恢复", role: .destructive) {
                text = AIPrompt.template
                model.resetPrompt()
                saved = false
            }
        } message: {
            Text("当前修改会丢掉。姓和名字数量仍然在配置里，不受影响。")
        }
    }

    private var placeholderTable: some View {
        VStack(spacing: 0) {
            ForEach(Array(AIPrompt.placeholderHelp.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 8) {
                    Text(item.0)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(DS.accent)
                        .frame(width: 92, alignment: .leading)
                    Text(item.1)
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink2)
                        .lineSpacing(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                if index < AIPrompt.placeholderHelp.count - 1 {
                    Divider().overlay(DS.line).padding(.leading, 11)
                }
            }
        }
        .padding(.vertical, 2)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1))
    }
}
