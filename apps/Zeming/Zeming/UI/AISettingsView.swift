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
    @State private var showModels = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                intro

                fieldGroup
                countRow
                outputCard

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
        .onAppear {
            draft = model.aiConfig
            if Probe.target == "aimodels" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showModels = true }
            }
        }
        .sheet(isPresented: $showModels) {
            ModelPickerView(model: $draft.model, config: draft)
        }
        .onChange(of: draft) { _ in
            if saved { saved = false }
        }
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
                Text("在 platform.minimaxi.com 的「账户管理 → 接口密钥」里创建一个 API Key，粘到下面即可。地址填到 /v1 就行，走 OpenAI 兼容的 chat/completions；点「模型」可以拉取接口里的模型列表直接挑，也可以换成任何 OpenAI 兼容的接口。")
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
            modelRow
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

    /// 模型这一行本身就是入口：点开就拉 /v1/models，从列表里挑
    private var modelRow: some View {
        Button {
            showModels = true
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("模型")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                    Spacer(minLength: 0)
                    Text("从接口选择")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.accent)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(DS.accent)
                }
                HStack(spacing: 6) {
                    Text(draft.model.isEmpty ? "未选择，点这里挑一个" : draft.model)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(draft.model.isEmpty ? DS.ink3 : DS.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    /// 输出预算与思考档位：推理模型最容易在这里翻车
    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("最大输出")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                Spacer(minLength: 0)
                Text("思考也算在里面")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
            }
            HStack(spacing: 6) {
                ForEach(AIConfig.tokenOptions, id: \.self) { t in
                    Button {
                        draft.maxTokens = t
                    } label: {
                        Text("\(t / 1000)k")
                            .font(.system(size: 12, weight: draft.maxTokens == t ? .semibold : .regular))
                            .foregroundStyle(draft.maxTokens == t ? .white : DS.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(draft.maxTokens == t ? DS.accent : DS.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(draft.maxTokens == t ? DS.accent : DS.line2, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().overlay(DS.line).padding(.vertical, 3)

            HStack(spacing: 6) {
                Text("思考档位")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                Spacer(minLength: 0)
                Text(draft.sendsEffort ? "只对 MiniMax M3.1 生效" : "当前模型不需要设")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
            }
            HStack(spacing: 6) {
                ForEach(AIConfig.effortOptions, id: \.self) { e in
                    Button {
                        draft.effort = e
                    } label: {
                        Text(AIConfig.effortLabel(e))
                            .font(.system(size: 12, weight: draft.effort == e ? .semibold : .regular))
                            .foregroundStyle(draft.effort == e ? .white : DS.ink2)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(draft.effort == e ? DS.accent : DS.card)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(draft.effort == e ? DS.accent : DS.line2, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .opacity(draft.sendsEffort ? 1 : 0.45)

            Text("档位越高想得越久、越吃 token。取名用「低」就够；遇到「只有思考没有正文」，先降档位、再加大输出。")
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
                .lineSpacing(3)
        }
        .card(padding: 13)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("说明")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.ink2)
            Text("· 地址写到 /v1 即可，App 会自动请求 /v1/chat/completions；填完整路径也认。\n· 点「模型」那一行会向 /v1/models 要一份列表，直接挑；服务商没开放这个接口时手动填模型名一样能用。\n· 必须是 https:// 开头（系统不允许明文 http），误填 http 会自动按 https 处理。\n· Token 只存在这台手机上（UserDefaults），不会上传到任何第三方；取名时才把「这一刻的八字 + 提示词」发给这个接口。\n· 返回 401 多半是 Token 错了；404 多为地址或模型名不对。\n· M3.1-Flash 的思考关不掉，思考也算在 max_tokens 里：档位默认给了「低」，输出给了 16k。日志里出现「只有思考没有正文」或 finish=length，就是预算不够——先降档位，再把输出调到 32k。\n· 超时默认 3 分钟：M3.1-Flash 思考档位高时会久一点，等不及可调到 5 或 10 分钟，或把模型换成 MiniMax-M3。等待时别锁屏、别切后台，系统会挂起请求。\n· 国内站连不上时，可把地址换成国际站 https://api.minimax.io/v1。")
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

// MARK: - 选择模型（GET /v1/models）

struct ModelPickerView: View {
    @Binding var model: String
    let config: AIConfig
    @Environment(\.dismiss) private var dismiss

    @State private var list: [String] = []
    @State private var loading = false
    @State private var errorText = ""
    @State private var rawError = ""
    @State private var query = ""
    @State private var manual = ""
    @State private var loaded = false

    private var filtered: [String] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return list }
        return list.filter { $0.lowercased().contains(q.lowercased()) }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    head
                    if loading { loadingCard }
                    if !errorText.isEmpty { errorCard }
                    if !list.isEmpty {
                        searchBar
                        listCard
                    }
                    manualCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 26)
            }
            .background(DS.bg)
            .navigationTitle("选择模型")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink2)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        fetch()
                    } label: {
                        Text(loading ? "拉取中…" : "刷新")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .foregroundStyle(loading ? DS.ink3 : DS.accent)
                    .disabled(loading)
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            // 打开就拉一次，省得再点
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { fetch() }
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("当前")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink3)
                Text(model.isEmpty ? "未选择" : model)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(DS.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            Text("GET " + AIEndpoint.models(from: config.baseURL).display)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(DS.ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.accentSoft))
    }

    private var loadingCard: some View {
        HStack(spacing: 9) {
            ProgressView().controlSize(.small).tint(DS.accent)
            Text("正在向接口要模型列表…")
                .font(.system(size: 11.5))
                .foregroundStyle(DS.ink2)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card))
    }

    private var errorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(DS.danger)
                    .padding(.top, 1)
                Text(errorText)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.danger)
                    .lineSpacing(3)
                Spacer(minLength: 0)
            }
            Text("有些服务商不开放 /models，返回 404 属正常；下面手动填模型名一样能用。")
                .font(.system(size: 10))
                .foregroundStyle(DS.ink3)
                .lineSpacing(3)
            if !rawError.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                AILogBox(title: "接口原始响应", text: rawError)
            }
            GhostButton(title: "重新拉取", icon: "arrow.clockwise") { fetch() }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.dangerSoft))
    }

    private var searchBar: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(DS.ink3)
            TextField("在 \(list.count) 个模型里搜", text: $query)
                .font(.system(size: 12.5))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(DS.ink3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(DS.card))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(DS.line, lineWidth: 1))
    }

    private var listCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(filtered.enumerated()), id: \.offset) { index, item in
                Button {
                    pick(item)
                } label: {
                    HStack(spacing: 8) {
                        Text(item)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(DS.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        if item == model {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(DS.accent)
                        }
                    }
                    .padding(.horizontal, 13)
                    .frame(height: 42)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if index < filtered.count - 1 {
                    Divider().overlay(DS.line).padding(.leading, 13)
                }
            }
            if filtered.isEmpty {
                Text("没有匹配的模型，换个关键词或手动填")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                    .padding(.vertical, 16)
            }
        }
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(DS.card))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(DS.line, lineWidth: 1))
    }

    private var manualCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("没在列表里？直接填")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.ink2)
            HStack(spacing: 8) {
                TextField(model.isEmpty ? "例如 MiniMax-M3.1-Flash" : model, text: $manual)
                    .font(.system(size: 12.5, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    let t = manual.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty else { return }
                    pick(t)
                } label: {
                    Text("用这个")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(manual.trimmingCharacters(in: .whitespaces).isEmpty ? DS.ink3 : .white)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(
                            Capsule().fill(manual.trimmingCharacters(in: .whitespaces).isEmpty ? DS.line2 : DS.accent)
                        )
                }
                .buttonStyle(.plain)
                .disabled(manual.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(DS.card))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(DS.line, lineWidth: 1))
    }

    private func pick(_ id: String) {
        model = id
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }

    private func fetch() {
        if Probe.target == "aimodels" {
            list = [
                "MiniMax-M3.1-Flash", "MiniMax-M3", "MiniMax-Text-01",
                "MiniMax-M2", "abab6.5s-chat", "abab6.5g-chat"
            ]
            errorText = ""
            loading = false
            return
        }
        if config.token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            list = []
            errorText = "还没有填 API Token，回到上一页填好，再来拉取模型列表。"
            return
        }
        loading = true
        errorText = ""
        rawError = ""
        Task {
            do {
                let items = try await AIService.models(config: config)
                list = items
            } catch {
                list = []
                errorText = AIErrorText.friendly(error)
                if let e = error as? AIServiceError { rawError = e.rawLog ?? "" }
            }
            loading = false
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
