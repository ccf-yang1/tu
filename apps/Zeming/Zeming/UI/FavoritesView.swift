import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showClear = false
    @State private var openedAI: AIResult?

    private var isEmpty: Bool {
        model.favoriteNames.isEmpty && model.favoriteMoments.isEmpty && model.favoriteAI.isEmpty
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            if isEmpty {
                EmptyStateView(
                    icon: "heart",
                    title: "还没有收藏",
                    message: "挑名字时点右边的心，或者在结果页收藏这一刻；\nAI 取名的结果会连出生时间一起存下来。",
                    actionTitle: "回排盘看看",
                    action: { model.tab = 0 }
                )
                .padding(.top, 60)
            } else {
                VStack(spacing: 12) {
                    if !model.favoriteNames.isEmpty {
                        SectionLabel(title: "名字", trailing: "\(model.favoriteNames.count) 个")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                            ForEach(model.favoriteNamesSorted) { entry in
                                favoriteCard(entry)
                            }
                        }
                    }

                    if !model.favoriteAI.isEmpty {
                        SectionLabel(title: "AI 取名", trailing: "\(model.favoriteAI.count) 次 · 连出生时刻一起存")
                            .padding(.top, 4)
                        VStack(spacing: 8) {
                            ForEach(model.aiFavoriteSorted) { r in
                                aiCard(r)
                            }
                        }
                    }

                    if !model.favoriteMoments.isEmpty {
                        SectionLabel(title: "出生时刻", trailing: "\(model.favoriteMoments.count) 个")
                            .padding(.top, 4)
                        VStack(spacing: 8) {
                            ForEach(model.favoriteMomentsSorted) { row in
                                momentRow(row)
                            }
                        }
                    }

                    Text("卸载 App 会连同收藏一起删掉。AI 取名的收藏存的是整份结果和那一刻的出生时间。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink3)
                        .padding(.top, 6)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
        .background(DS.bg)
        .navigationTitle("收藏")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if !isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("清空") { showClear = true }
                        .font(.system(size: 13))
                        .foregroundStyle(DS.ink3)
                }
            }
        }
        .alert("清空收藏？", isPresented: $showClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { model.clearFavorites() }
        } message: {
            Text("\(model.favoriteNames.count) 个名字、\(model.favoriteMoments.count) 个出生时刻、\(model.favoriteAI.count) 次 AI 取名会一起删除，不能恢复。排盘数据和名字库不受影响。")
        }
        .fullScreenCover(item: $openedAI) { r in
            AIFavoriteView(result: r)
                .environmentObject(model)
        }
    }

    private func favoriteCard(_ entry: NameEntry) -> some View {
        ZStack(alignment: .topTrailing) {
            NavigationLink(value: Route.detail(entry)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.full(model.surname))
                        .font(DS.serif(21, .semibold))
                        .foregroundStyle(DS.ink)
                    Text(entry.py)
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                    ElementTag(text: entry.elementLabel, element: entry.main)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(DS.card)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(DS.line, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Button {
                model.toggleName(entry.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(DS.ink3)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(DS.bg2))
            }
            .buttonStyle(.plain)
            .padding(6)
        }
    }

    private func aiCard(_ r: AIResult) -> some View {
        Button {
            openedAI = r
        } label: {
            HStack(spacing: 10) {
                VStack(spacing: 2) {
                    Text(String((r.tapStamp ?? r.date).prefix(10)))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DS.ink)
                        .lineLimit(1)
                    Text(r.week + " " + r.clockText)
                        .font(.system(size: 9))
                        .foregroundStyle(DS.ink3)
                        .lineLimit(1)
                }
                .frame(width: 66, alignment: .leading)

                VStack(alignment: .leading, spacing: 3) {
                    Text(r.summary.isEmpty ? "AI 按这一刻取了 \(r.names.count) 个名字" : r.summary)
                        .font(.system(size: 12))
                        .foregroundStyle(DS.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(r.clockText) · 真太阳时 \(r.trueClock) · 宜补 \(r.direction)")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(spacing: 2) {
                    Text("\(r.names.count)")
                        .font(DS.serif(17, .semibold))
                        .foregroundStyle(DS.accent)
                    Text("个名字")
                        .font(.system(size: 9))
                        .foregroundStyle(DS.ink3)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous).fill(DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(DS.accent.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                model.toggleAI(r)
            } label: {
                Label("删除这次取名", systemImage: "trash")
            }
        }
    }

    private func momentRow(_ row: BaziRow) -> some View {
        NavigationLink(value: Route.result(row)) {
            HStack(spacing: 10) {
                VStack(spacing: 1) {
                    Text(model.shortDate(row.date))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Text(row.week)
                        .font(.system(size: 9))
                        .foregroundStyle(DS.ink3)
                }
                .frame(width: 48)

                VStack(alignment: .leading, spacing: 3) {
                    Text(row.slot + " · " + row.shichen)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(DS.ink)
                    Text("宜\(row.direction) · 男 \(model.candidates(for: row, sex: "男").count) / 女 \(model.candidates(for: row, sex: "女").count)")
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(row.pillars.prefix(4).joined(separator: " "))
                        .font(DS.serif(10.5))
                        .foregroundStyle(DS.ink2)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous).fill(DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(DS.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 设置

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showClear = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                appCard

                groupTitle("数据")
                VStack(spacing: 0) {
                    infoRow(icon: "calendar", title: "排盘范围", value: "\(model.rangeText) · \(model.dayCount) 天")
                    divider
                    infoRow(icon: "clock", title: "时间粒度", value: "10 分钟 · 6,336 格")
                    divider
                    infoRow(icon: "book.closed", title: "名字库", value: "\(model.names.count) 个 · 9 类出处 · 五行各 40")
                    divider
                    infoRow(icon: "doc.text", title: "数据版本", value: model.version + " · 上海真太阳时")
                }
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1))

                groupTitle("AI 取名")
                VStack(spacing: 0) {
                    NavigationLink(value: Route.aiConfig) {
                        navRow(icon: "cpu", title: "大模型 API 配置",
                               value: model.aiConfig.isReady ? model.aiConfig.model : "未配置")
                    }
                    .buttonStyle(.plain)
                    divider
                    NavigationLink(value: Route.aiPrompt) {
                        navRow(icon: "text.alignleft", title: "提示词模版",
                               value: model.isPromptCustom ? "已修改" : "默认")
                    }
                    .buttonStyle(.plain)
                }
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1))

                groupTitle("关于")
                VStack(spacing: 0) {
                    NavigationLink(value: Route.about) {
                        navRow(icon: "info.circle", title: "数据与免责说明")
                    }
                    .buttonStyle(.plain)
                    divider
                    NavigationLink(value: Route.about) {
                        navRow(icon: "star", title: "关于择名")
                    }
                    .buttonStyle(.plain)
                }
                .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1))

                groupTitle("危险操作")
                Button {
                    showClear = true
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(DS.dangerSoft)
                                .frame(width: 30, height: 30)
                            Image(systemName: "trash")
                                .font(.system(size: 13))
                                .foregroundStyle(DS.danger)
                        }
                        Text("清空收藏")
                            .font(.system(size: 14))
                            .foregroundStyle(DS.danger)
                        Spacer()
                        Text("\(model.favoriteNames.count) 名 · \(model.favoriteMoments.count) 刻 · \(model.favoriteAI.count) 次 AI")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.ink3)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1))
                }
                .buttonStyle(.plain)

                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: "info.circle").font(.system(size: 11))
                    Text("排盘与名字库都在本机；只有点「AI 取名」时，才会把这一刻的八字和提示词发给你配置的模型接口。卸载 App 会删除收藏。")
                        .font(.system(size: 10.5))
                        .lineSpacing(3)
                }
                .foregroundStyle(DS.ink3)
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0xFBF7EE)))
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 26)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
        .alert("清空收藏？", isPresented: $showClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { model.clearFavorites() }
        } message: {
            Text("\(model.favoriteNames.count) 个名字、\(model.favoriteMoments.count) 个出生时刻、\(model.favoriteAI.count) 次 AI 取名会一起删除，不能恢复。")
        }
    }

    private var appCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(DS.accent)
                    .frame(width: 52, height: 52)
                Text("名")
                    .font(DS.serif(26, .bold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("择名")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(DS.ink)
                Text("按出生时刻排八字，为宝宝择一个合时的名字")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink2)
            }
            Spacer()
        }
        .card(padding: 14)
    }

    private func groupTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(DS.ink3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .padding(.top, 2)
    }

    private var divider: some View {
        Divider().overlay(DS.line).padding(.leading, 52)
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0xFBF1E6))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(DS.accent)
            }
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(DS.ink)
            Spacer()
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(DS.ink3)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
    }

    private func navRow(icon: String, title: String, value: String? = nil) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: 0xF3EEE4))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(DS.ink2)
            }
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(DS.ink)
            Spacer()
            if let value {
                Text(value)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.ink3)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .contentShape(Rectangle())
    }
}

// MARK: - 免责

struct AboutView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text("择名 1.7")
                    .font(DS.serif(24, .bold))
                    .foregroundStyle(DS.ink)
                Text("把「2027-02-15 ～ 03-30 上海真太阳时 · 杨姓八字五行名字速查」这张网页表，改成能按出生时刻查的手机 App。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(4)

                section("数据范围", "6,336 条排盘（44 天 × 144 格），\(model.names.count) 个双字名（五行各 40，男女各 100）。全部打包在本机，不联网。")
                section("八字口径", "四柱按北京时间排，真太阳时用于校对时辰。跨日格、惊蛰换月等特殊情况在结果页单独标注。")
                section("五行与宜补", "五行个数只数明面八个字，不含藏干；强弱与宜补是粗判，不是喜用神结论。不同流派可能有差异。")
                section("名字来源", "出处分九类：诗经、楚辞、诗词、诸子、典籍、成语，以及山川、四时、祝愿三类意象。引文按常见版本核对，意象类不强行攀附原句。")
                section("名字匹配", "按名字逐字五行与宜补方向求交集，只做筛选，不打吉凶分，也不做八字合盘。姓氏可改，名字库里都是双字名。")
                section("隐私", "排盘、名字库与收藏都在本机 UserDefaults，不上传、不同步。只有点「AI 取名」时，才会把这一刻的四柱和你的提示词发给你配置的模型接口；Token 也只存在这台手机上。")
                section("AI 取名", "默认接 MiniMax（OpenAI 兼容接口）。模型返回的 JSON 会渲染成取名面板，收藏时整份结果与出生时刻一起保存。模型给的名字、出处与五行请再人工核对。")

                Text("内容仅供参考，取名请结合家人意见与读音、字义、重名率一起判断。")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                    .lineSpacing(4)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("数据与免责")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(DS.ink)
            Text(body)
                .font(.system(size: 12))
                .foregroundStyle(DS.ink2)
                .lineSpacing(5)
        }
    }
}
