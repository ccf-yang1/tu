import SwiftUI

// MARK: - 原始返回日志框

/// 模型没按 JSON 回来时，把原话摊开给你看。
/// 收起时只有一行标题，展开后可滚动、可选中、一键复制。
struct AILogBox: View {
    var title: String = "模型原始返回"
    let text: String
    var meta: String = ""
    var startExpanded: Bool = false

    @State private var expanded: Bool
    @State private var copied = false

    init(title: String = "模型原始返回", text: String, meta: String = "", startExpanded: Bool = false) {
        self.title = title
        self.text = text
        self.meta = meta
        self.startExpanded = startExpanded
        _expanded = State(initialValue: startExpanded)
    }

    private var lineCount: Int {
        max(1, text.components(separatedBy: .newlines).count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { expanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "terminal")
                        .font(.system(size: 11))
                        .foregroundStyle(DS.accent)
                    Text(title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Text("\(text.count) 字 · \(lineCount) 行")
                        .font(.system(size: 9.5))
                        .foregroundStyle(DS.ink3)
                    Spacer(minLength: 0)
                    Text(expanded ? "收起" : "展开")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.accent)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(DS.accent)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !meta.isEmpty {
                Text(meta)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 11)
                    .padding(.bottom, 8)
            }

            if expanded {
                ScrollView(showsIndicators: true) {
                    Text(text)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(DS.ink2)
                        .lineSpacing(2.5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .frame(height: 168)
                .background(Color(hex: 0xF8F2E7))
            }

            Divider().overlay(DS.line)

            HStack(spacing: 8) {
                Text(expanded ? "可长按选中片段，也可整段复制" : "展开看看模型到底返回了什么")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                Spacer(minLength: 0)
                Button {
                    UIPasteboard.general.string = text
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10, weight: .semibold))
                        Text(copied ? "已复制" : "复制")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(Capsule().fill(DS.accentSoft))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
        }
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line2, lineWidth: 1)
        )
    }
}

// MARK: - 时刻卡

struct AIMomentCard: View {
    let result: AIResult

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text(result.isNowMoment ? "取名这一刻" : "指定时刻")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink2)
                Spacer()
                Text("AI 取名")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 7)
                    .frame(height: 18)
                    .background(Capsule().fill(DS.accentSoft))
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(result.dayText)
                    .font(DS.serif(22, .bold))
                    .foregroundStyle(DS.ink)
                Text(result.week)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.ink3)
                Spacer()
                Text(result.timeText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink)
            }
            HStack(spacing: 6) {
                Text("真太阳时 \(result.trueClock)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                if let tap = result.tapText {
                    Text(result.isNowMoment
                         ? "· 点按 \(String(tap.suffix(8)))"
                         : "· 指定 \(String(tap.suffix(5)))")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Text(result.bazi)
                .font(DS.serif(16, .semibold))
                .foregroundStyle(DS.ink)
                .tracking(1)
            HStack(spacing: 6) {
                SoftTag(text: "日主 \(result.dayMaster)")
                SoftTag(text: result.strength)
                SoftTag(text: "宜补 \(result.direction)", color: DS.accent, bg: DS.accentSoft)
                Spacer()
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFFDF9), Color(hex: 0xFBF3E6)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: 0xEFE2D1), lineWidth: 1)
        )
    }
}

// MARK: - 名字卡

struct AINameCard: View {
    let name: AIName
    let surname: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(surname + name.name)
                    .font(DS.serif(25, .semibold))
                    .foregroundStyle(DS.ink)
                Text(name.pinyin)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                ElementTag(text: name.elementLabel, element: name.main)
                SoftTag(
                    text: name.gender,
                    color: name.gender == "男" ? Color(hex: 0x8A7C6E) : Color(hex: 0xA8654F),
                    bg: name.gender == "男" ? Color(hex: 0xF3EEE4) : Color(hex: 0xF5E8E3)
                )
                Spacer(minLength: 0)
            }

            if !name.quote.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("“" + name.quote + "”")
                        .font(DS.serif(12.5))
                        .foregroundStyle(DS.ink2)
                        .lineSpacing(3)
                    Text(name.source)
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                }
            } else if !name.source.isEmpty {
                Text(name.source)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
            }

            if !name.meaning.isEmpty {
                Text(name.meaning)
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.ink)
                    .lineSpacing(3)
            }

            if !name.reason.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Text("这一盘")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DS.accent)
                        .padding(.horizontal, 5)
                        .frame(height: 16)
                        .background(Capsule().fill(Color.white.opacity(0.7)))
                        .padding(.top, 1)
                    Text(name.reason)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: 0x7A4636))
                        .lineSpacing(3)
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DS.accentSoft)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 13)
    }
}

// MARK: - 结果内容

struct AIResultContent: View {
    let result: AIResult
    var showActions: Bool = true
    @EnvironmentObject private var model: AppModel

    private var fav: Bool { model.isAIFavorite(result) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 11) {
                AIMomentCard(result: result)

                if !result.summary.isEmpty {
                    HStack(alignment: .top, spacing: 7) {
                        Image(systemName: "quote.opening")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.gold)
                            .padding(.top, 2)
                        Text(result.summary)
                            .font(.system(size: 12.5))
                            .foregroundStyle(DS.ink2)
                            .lineSpacing(4)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card2)
                    )
                }

                SectionLabel(title: "这一组名字", trailing: "\(result.names.count) 个 · \(result.model)")

                ForEach(result.names) { name in
                    AINameCard(name: name, surname: result.surname)
                }

                if let raw = result.raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    AILogBox(title: "这次模型的原话", text: raw)
                        .padding(.top, 2)
                }

                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle").font(.system(size: 10.5))
                    Text("名字由大模型按你的提示词生成，出处与五行请再核对一遍；收藏时会连同这一时刻的八字一起存下来。")
                        .font(.system(size: 10))
                        .lineSpacing(3)
                }
                .foregroundStyle(DS.ink3)
                .padding(.horizontal, 4)
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, showActions ? 96 : 24)
        }
        .background(DS.bg)
        .safeAreaInset(edge: .bottom) {
            if showActions {
                HStack(spacing: 9) {
                    Button {
                        model.toggleAI(result)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: fav ? "heart.fill" : "heart")
                                .font(.system(size: 15))
                            Text(fav ? "已收藏这一刻" : "收藏这一刻")
                                .font(.system(size: 14.5, weight: .semibold))
                        }
                        .foregroundStyle(fav ? DS.accent : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(fav ? DS.card : DS.accent)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(fav ? DS.accent.opacity(0.4) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 8)
                .background(DS.bg.opacity(0.96))
            }
        }
    }
}

// MARK: - 生成流程

struct AIFlowView: View {
    let row: BaziRow
    /// 这次取名的时刻
    let tap: Date
    /// now = 点按钮那一秒；fixed = 用户指定
    var kind: AIMomentKind = .now
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private enum Phase { case running, done, failed }
    @State private var phase: Phase = .running
    @State private var result: AIResult?
    @State private var errorText = ""
    @State private var showConfig = false
    @State private var attempt = 0
    @State private var started = false
    @State private var elapsed = 0
    /// 失败时模型的原话
    @State private var logText = ""
    @State private var logTitle = "模型原始返回"
    @State private var logMeta = ""
    @State private var logHint = ""
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .running:
                    runningView
                case .done:
                    if let result {
                        AIResultContent(result: result)
                    }
                case .failed:
                    failedView
                }
            }
            .background(DS.bg)
            .overlay(alignment: .top) {
                if let toast {
                    Text(toast)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(Capsule().fill(DS.ink.opacity(0.88)))
                        .padding(.top, 10)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle(phase == .running
                             ? (kind.isNow ? "正在取名" : "按指定时刻取名")
                             : "AI 取名")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink2)
                }
                if phase == .done {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            run()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(DS.ink2)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showConfig) {
            NavigationStack {
                AIConfigView()
                    .environmentObject(model)
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if Probe.target == "ailog" {
                let demo = AIServiceError.truncated(
                    Probe.mockRaw,
                    ChatMeta(model: "MiniMax-M3.1-Flash", effort: "max", finish: "length",
                             promptTokens: 2314, completionTokens: 8000)
                )
                errorText = AIErrorText.friendly(demo)
                logText = Probe.mockRaw
                logTitle = demo.logTitle
                logMeta = demo.meta.text
                logHint = "先把「思考档位」降到「低」，再把「最大输出」调到 32k。M3.1-Flash 的思考关不掉，思考也算 token，预算不够就不会写正文。"
                phase = .failed
                return
            }
            if Probe.target == "airun" {
                return
            }
            run()
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            if phase == .running { elapsed += 1 }
        }
    }

    /// 填好这一刻八字、姓名、数量的完整提示词，可直接拿到网页版里对比
    private var promptText: String {
        AIPrompt.render(model.aiPrompt, row: row, surname: model.surname,
                        count: model.aiConfig.count, tap: tap, kind: kind)
    }

    private func copyPrompt() {
        UIPasteboard.general.string = promptText
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.easeOut(duration: 0.18)) { toast = "提示词已复制，可直接贴去网页版" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }

    private var tapText: String {
        let f = AIService.tapFormatter.string(from: tap)
        let minute = String(f.prefix(16)).replacingOccurrences(of: "-", with: "/")
        return kind.isNow ? minute + ":" + String(f.suffix(2)) : minute
    }

    private var elapsedNote: String {
        let limit = model.aiConfig.timeout
        if elapsed < 3 {
            return "推理模型通常要几十秒，别锁屏、别切后台 · 最长等 \(limit) 秒"
        }
        return "已等 \(elapsed) 秒 · 最长等 \(limit) 秒，别锁屏"
    }

    // MARK: 生成中

    private var runningView: some View {
        VStack(spacing: 18) {
            Spacer()

            ZStack {
                Circle()
                    .stroke(DS.line2, lineWidth: 2)
                    .frame(width: 74, height: 74)
                ProgressView()
                    .controlSize(.large)
                    .tint(DS.accent)
            }

            VStack(spacing: 5) {
                Text(kind.isNow ? "正在按这一刻的八字取名" : "正在按指定时刻的八字取名")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ink)

                Text(kind.isNow ? "点击那一刻 \(tapText)" : "你指定的是 \(tapText)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(DS.ink2)
                    .monospacedDigit()

                Text("四柱与宜补发给 \(model.aiConfig.model)")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 26)

            VStack(alignment: .leading, spacing: 5) {
                Text(row.bazi)
                    .font(DS.serif(15, .semibold))
                    .foregroundStyle(DS.ink)
                Text("日主 \(row.dayMaster) \(row.strength) · 宜补 \(row.direction)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1))
            .padding(.horizontal, 24)

            Text(elapsedNote)
                .font(.system(size: 10.5))
                .foregroundStyle(elapsed > model.aiConfig.timeout - 20 ? DS.accent : DS.ink3)
                .padding(.top, 4)

            VStack(spacing: 5) {
                Button {
                    copyPrompt()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11.5, weight: .medium))
                        Text("复制提示词")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .foregroundStyle(DS.ink)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Capsule().fill(DS.card))
                    .overlay(Capsule().stroke(DS.line2, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Text("已填好这一刻的八字与姓氏，共 \(promptText.count) 字")
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.top, 2)

            if !model.aiConfig.isReady {
                VStack(spacing: 9) {
                    Text("还没有填 API Token")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DS.danger)
                    Button {
                        showConfig = true
                    } label: {
                        Text("去填 Token")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .frame(height: 38)
                            .background(Capsule().fill(DS.accent))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 10)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 失败

    private var failedView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(DS.accent)
                    .padding(.top, 20)

                Text("这次没取成")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(DS.ink)

                Text(errorText)
                    .font(.system(size: 12))
                    .foregroundStyle(DS.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 6)

                if !logText.isEmpty {
                    AILogBox(title: logTitle, text: logText, meta: logMeta, startExpanded: true)
                        .padding(.top, 4)
                }

                VStack(spacing: 9) {
                    PrimaryButton(title: "再试一次", icon: "arrow.clockwise") {
                        run()
                    }
                    HStack(spacing: 9) {
                        GhostButton(title: "复制提示词", icon: "doc.on.doc") {
                            copyPrompt()
                        }
                        GhostButton(title: "改配置", icon: "gearshape") {
                            showConfig = true
                        }
                    }
                }
                .padding(.top, 6)

                if !logHint.isEmpty {
                    Text(logHint)
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                        .lineSpacing(3.5)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 26)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 请求

    private func friendly(_ error: Error) -> String {
        AIErrorText.friendly(error)
    }

    private func run() {
        guard model.aiConfig.isReady else {
            phase = .failed
            errorText = "还没有填 API Token。\n去「设置 → 大模型 API 配置」填一个，只要 Token 就能用。"
            return
        }
        attempt += 1
        let current = attempt
        elapsed = 0
        phase = .running
        result = nil
        errorText = ""
        logText = ""
        logMeta = ""
        logHint = ""
        Task {
            do {
                let r = try await model.generateAI(for: row, tap: tap, kind: kind)
                guard current == attempt else { return }
                result = r
                phase = .done
            } catch {
                guard current == attempt else { return }
                errorText = friendly(error)
                if let e = error as? AIServiceError {
                    logText = e.rawLog ?? ""
                    logTitle = e.logTitle
                    logMeta = e.meta.text
                    switch e {
                    case .truncated, .thinkingOnly:
                        logHint = "先把「思考档位」降到「低」，再把「最大输出」调到 32k。M3.1-Flash 的思考关不掉，思考也算 token，预算不够就不会写正文。"
                    case .notJSON, .badShape:
                        logHint = "核对一下日志：多半是模型在 JSON 前后多写了说明，或把字段名换了。把提示词里「只输出 JSON、不要解释」再强调一遍，通常就能回来。"
                    default:
                        logHint = ""
                    }
                }
                phase = .failed
            }
        }
    }
}

// MARK: - 从收藏打开

struct AIFavoriteView: View {
    let result: AIResult
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AIResultContent(result: result)
                .navigationTitle("收藏的取名")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("完成") { dismiss() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.accent)
                    }
                }
        }
    }
}
