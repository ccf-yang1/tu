import SwiftUI

struct NameDetailView: View {
    let entry: NameEntry
    @EnvironmentObject private var model: AppModel

    private var currentWanted: Set<String> {
        model.currentRow?.wanted ?? []
    }

    private var fillText: String {
        let hit = entry.els.filter { currentWanted.contains($0) }
        if hit.isEmpty { return "通用" }
        var unique: [String] = []
        for h in hit where !unique.contains(h) { unique.append(h) }
        return "补" + unique.joined()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                hero
                meaningCard
                elementsCard
                spansLink
                disclaimer
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 96)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("名字详情")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
    }

    private var hero: some View {
        VStack(spacing: 8) {
            Text(entry.name)
                .font(DS.serif(42, .bold))
                .foregroundStyle(DS.ink)
            Text(entry.py)
                .font(.system(size: 12))
                .foregroundStyle(DS.ink3)
                .tracking(1)
            HStack(spacing: 6) {
                SoftTag(
                    text: entry.sex,
                    color: entry.sex == "男" ? Color(hex: 0x8A7C6E) : Color(hex: 0xA8654F),
                    bg: entry.sex == "男" ? Color(hex: 0xF3EEE4) : Color(hex: 0xF5E8E3)
                )
                ElementTag(text: "五行 · " + entry.elementLabel, element: entry.main, height: 21)
                ElementTag(text: fillText, element: entry.main, solid: true, height: 21)
            }
            if !entry.quote.isEmpty {
                Text("“" + entry.quote + "”")
                    .font(DS.serif(13))
                    .foregroundStyle(DS.ink2)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.top, 6)
                Text(entry.src)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
            } else {
                Text(entry.src)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFFDF9), Color(hex: 0xFBF4E7)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: 0xEFE2D1), lineWidth: 1)
        )
    }

    private var meaningCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("用意")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
            Text(entry.mean)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(DS.ink)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private var elementsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("五行拆解")
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink3)
            Text(breakdown)
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink2)
                .lineSpacing(5)
            HStack(spacing: 6) {
                ForEach(Array(zip(nameChars, entry.els).enumerated()), id: \.offset) { _, pair in
                    HStack(spacing: 3) {
                        Text(pair.0)
                            .font(DS.serif(15, .semibold))
                            .foregroundStyle(DS.ink)
                        Text(pair.1)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(DS.elementColor(pair.1))
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(DS.elementSoft(pair.1))
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private var nameChars: [String] {
        Array(entry.name).dropFirst().map(String.init)
    }

    private var breakdown: String {
        let pairs = zip(nameChars, entry.els).map { "「\($0.0)」属\($0.1)" }
        var text = pairs.joined(separator: "，") + "。"
        text += "整体偏\(entry.main)"
        let hit = entry.els.filter { currentWanted.contains($0) }
        if hit.isEmpty {
            text += "；这一盘宜补\(model.currentRow?.direction ?? "—")，它不在方向上，但字义与读音仍可挑。"
        } else {
            var unique: [String] = []
            for h in hit where !unique.contains(h) { unique.append(h) }
            text += "，正好补这一盘最缺的\(unique.joined())。"
        }
        return text
    }

    private var spansLink: some View {
        NavigationLink(value: Route.spans(entry)) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("适配时段")
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink3)
                    Text("在 \(model.spanTotal(for: entry)) 个 10 分钟格里合适")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(DS.ink)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink3)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    private var disclaimer: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle").font(.system(size: 11))
            Text("出处与用意按常见经典整理；五行按字形、字义粗分，不同流派可能有差异。")
                .font(.system(size: 10.5))
                .lineSpacing(3)
        }
        .foregroundStyle(DS.ink3)
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private var bottomBar: some View {
        HStack(spacing: 9) {
            Button {
                model.toggleName(entry.id)
            } label: {
                Image(systemName: model.isNameFavorite(entry.id) ? "heart.fill" : "heart")
                    .font(.system(size: 19))
                    .foregroundStyle(model.isNameFavorite(entry.id) ? DS.accent : DS.ink2)
                    .frame(width: 46, height: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.card))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DS.line2, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Button {
                model.toggleName(entry.id)
            } label: {
                Text(model.isNameFavorite(entry.id) ? "已收藏" : "收藏这个名字")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.isNameFavorite(entry.id) ? DS.accent : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(model.isNameFavorite(entry.id) ? DS.card : DS.accent)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(model.isNameFavorite(entry.id) ? DS.accent.opacity(0.4) : Color.clear, lineWidth: 1)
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

// MARK: - 适配时段

struct NameSpansView: View {
    let entry: NameEntry
    @EnvironmentObject private var model: AppModel

    private var total: Int { model.spanTotal(for: entry) }
    private var topDays: [(date: String, count: Int)] { model.spanTopDays(for: entry, limit: 40) }
    private var maxCount: Int { max(1, topDays.first?.count ?? 1) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                intro
                SectionLabel(title: "按日期", trailing: "共 \(model.dayCount) 天")
                daysCard
                Text("点任意一天，回到排盘看当天的第一个合适时刻。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(entry.name + " · 适配时段")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("在 \(model.rangeText) 的 6,336 个时刻里，有 \(total) 个适合「\(entry.name)」。")
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink)
                .lineSpacing(4)
            Text("判断方式：这个名字主五行属\(entry.main)，只取主补方向为「\(entry.main)」的时刻；不把两个字都算进去，避免每个格子都合适。")
                .font(.system(size: 11))
                .foregroundStyle(DS.ink2)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.card2)
        )
    }

    private var daysCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(topDays.enumerated()), id: \.offset) { index, item in
                Button {
                    model.jump(to: item.date, name: entry)
                } label: {
                    HStack(spacing: 8) {
                        Text(model.shortDate(item.date))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(DS.ink)
                            .frame(width: 46, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(hex: 0xF3ECE2))
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(DS.accent.opacity(0.75))
                                    .frame(width: geo.size.width * CGFloat(item.count) / CGFloat(maxCount))
                            }
                        }
                        .frame(height: 8)
                        Text("\(item.count) 格")
                            .font(.system(size: 10.5))
                            .foregroundStyle(DS.ink2)
                            .frame(width: 44, alignment: .trailing)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if index < topDays.count - 1 {
                    Divider().overlay(DS.line).padding(.leading, 12)
                }
            }
        }
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }
}
