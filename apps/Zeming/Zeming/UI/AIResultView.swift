import SwiftUI

// MARK: - 时刻卡

struct AIMomentCard: View {
    let result: AIResult

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Text("宝宝出生时刻")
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
            Text("真太阳时 \(result.trueClock) · 北京时间 \(result.time)")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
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

                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle").font(.system(size: 10.5))
                    Text("名字由大模型按你的提示词生成，出处与五行请再核对一遍；收藏时会连同这一刻的出生时间一起存下来。")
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
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private enum Phase { case running, done, failed }
    @State private var phase: Phase = .running
    @State private var result: AIResult?
    @State private var errorText = ""
    @State private var showConfig = false
    @State private var attempt = 0
    @State private var started = false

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
            .navigationTitle(phase == .done ? "AI 取名" : "正在取名")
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
            run()
        }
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

            VStack(spacing: 6) {
                Text("正在按这一刻的八字取名")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text("把 \(row.date) \(row.time) 的四柱与宜补发给 \(model.aiConfig.model)")
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .padding(.horizontal, 30)
            }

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

            Text("推理模型通常要十几秒，别锁屏")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
                .padding(.top, 4)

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
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "exclamationmark.bubble")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(DS.accent)
            Text("这次没取成")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(DS.ink)
            Text(errorText)
                .font(.system(size: 12))
                .foregroundStyle(DS.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 26)

            VStack(spacing: 9) {
                PrimaryButton(title: "再试一次", icon: "arrow.clockwise") {
                    run()
                }
                GhostButton(title: "改 API 配置", icon: "gearshape") {
                    showConfig = true
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 6)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 请求

    private func friendly(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorNotConnectedToInternet:
                return "手机没有联网。\nAI 取名要联网，排盘和名字库不受影响。"
            case NSURLErrorTimedOut:
                return "请求超时了。\n推理模型比较慢，可以再试一次。"
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
                return "连不上接口地址。\n检查一下 Base URL，或者换个网络再试。"
            default:
                return error.localizedDescription
            }
        }
        return error.localizedDescription
    }

    private func run() {
        guard model.aiConfig.isReady else {
            phase = .failed
            errorText = "还没有填 API Token。\n去「设置 → 大模型 API 配置」填一个，只要 Token 就能用。"
            return
        }
        attempt += 1
        let current = attempt
        phase = .running
        result = nil
        errorText = ""
        Task {
            do {
                let r = try await model.generateAI(for: row)
                guard current == attempt else { return }
                result = r
                phase = .done
            } catch {
                guard current == attempt else { return }
                errorText = friendly(error)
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
