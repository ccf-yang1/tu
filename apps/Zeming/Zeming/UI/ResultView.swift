import SwiftUI

// MARK: - 四柱

struct ResultView: View {
    let row: BaziRow

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                hero
                pillarsCard
                if !row.note.isEmpty {
                    noteCard
                }
                NavigationLink(value: Route.elements(row)) {
                    HStack(spacing: 7) {
                        Text("看五行与宜补")
                            .font(.system(size: 15, weight: .semibold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.accent)
                    )
                }
                .buttonStyle(.plain)

                Text("四柱按北京时间排，真太阳时用于校对时辰。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 26)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("四柱")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                Image(systemName: "sun.max")
                    .font(.system(size: 13))
                    .foregroundStyle(DS.accent)
                Text(row.date + " · " + row.slot)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(DS.ink)
                Spacer()
                Text(row.shichen)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DS.accent)
                    .padding(.horizontal, 7)
                    .frame(height: 20)
                    .background(Capsule().fill(DS.accentSoft))
            }
            HStack(spacing: 10) {
                Text("真太阳时 " + shortTrue)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink2)
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
                Text(row.week)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink2)
                Spacer()
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFFDF9), Color(hex: 0xFBF5EA)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color(hex: 0xEFE2D1), lineWidth: 1)
        )
    }

    private var shortTrue: String {
        let parts = row.trueTime.split(separator: " ")
        return parts.last.map(String.init) ?? row.trueTime
    }

    private var pillarsCard: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                pillarColumn(index: i)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    private func pillarColumn(index i: Int) -> some View {
        let labels = ["年柱", "月柱", "日柱", "时柱"]
        let pillar = i < row.pillars.count ? row.pillars[i] : "—"
        let chars = Array(pillar)
        let stem = chars.count > 0 ? String(chars[0]) : "—"
        let branch = chars.count > 1 ? String(chars[1]) : "—"
        let isDay = i == 2

        return VStack(spacing: 7) {
            Text(labels[i])
                .font(.system(size: 9.5))
                .foregroundStyle(isDay ? DS.accent : DS.ink3)
            VStack(spacing: 2) {
                Text(stem)
                    .font(DS.serif(30, .bold))
                    .foregroundStyle(DS.elementColor(ZemLogic.stemElement(stem)))
                Text(branch)
                    .font(DS.serif(30, .bold))
                    .foregroundStyle(DS.elementColor(ZemLogic.branchElement(branch)))
            }
            Text(ZemLogic.stemElement(stem) + ZemLogic.branchElement(branch))
                .font(.system(size: 9))
                .foregroundStyle(DS.ink3)
            if isDay {
                Text("日主")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(height: 15)
                    .background(Capsule().fill(DS.accent))
            } else {
                Color.clear.frame(height: 15)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isDay ? DS.accentSoft.opacity(0.55) : Color(hex: 0xFCFAF6))
        )
    }

    private var noteCard: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(DS.gold)
                .padding(.top, 1)
            Text(row.note)
                .font(.system(size: 11))
                .foregroundStyle(Color(hex: 0x7A6242))
                .lineSpacing(3)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0xFBF7EE))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: 0xEFE4D2), lineWidth: 1)
        )
    }
}

// MARK: - 五行与宜补

struct ElementView: View {
    let row: BaziRow
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                summaryCard
                fiveCard
                threeCell
                favorCard
                NavigationLink(value: Route.candidates(row)) {
                    HStack(spacing: 7) {
                        Text("看这一盘的名字候选")
                            .font(.system(size: 15, weight: .semibold))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.accent)
                    )
                }
                .buttonStyle(.plain)

                Text("五行个数只数明面八个字，不含藏干；宜补是粗判，不是喜用神结论。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 26)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("五行与宜补")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryCard: some View {
        HStack(spacing: 7) {
            Image(systemName: "sun.max")
                .font(.system(size: 12))
                .foregroundStyle(DS.accent)
            Text(row.date + " · " + row.slot)
                .font(.system(size: 11.5))
                .foregroundStyle(DS.ink2)
            Spacer()
            Text(row.dayMaster + " · " + row.strength)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.accent)
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    private var fiveCard: some View {
        VStack(spacing: 9) {
            HStack {
                Text("五行个数")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Spacer()
                Text(row.counts)
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink3)
            }
            ForEach(Array(row.fiveCounts.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 9) {
                    Text(item.element)
                        .font(DS.serif(15, .bold))
                        .foregroundStyle(item.count == 0 ? DS.ink3 : DS.elementColor(item.element))
                        .frame(width: 18)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color(hex: 0xF3ECE2))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(DS.elementColor(item.element))
                                .frame(width: max(item.count == 0 ? 0 : 4,
                                                 geo.size.width * CGFloat(item.count) / 4.0))
                        }
                    }
                    .frame(height: 8)
                    Text("\(item.count)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(item.count == 0 ? DS.ink3 : DS.ink2)
                        .frame(width: 16, alignment: .trailing)
                }
            }
        }
        .card(padding: 14)
    }

    private var threeCell: some View {
        HStack(spacing: 8) {
            infoCell("日主", row.dayMaster, DS.ink)
            infoCell("强弱", row.strength, DS.ink)
            infoCell("偏旺 / 偏弱", row.dominant + " / " + row.weakElement, DS.ink2)
        }
    }

    private func infoCell(_ label: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
            Text(value)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
    }

    private var favorCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(DS.line, lineWidth: 9)
                Circle()
                    .trim(from: 0, to: min(1, CGFloat(row.wanted.count) / 5.0))
                    .stroke(DS.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Text(row.direction)
                        .font(DS.serif(19, .bold))
                        .foregroundStyle(DS.ink)
                    Text("宜补")
                        .font(.system(size: 8.5))
                        .foregroundStyle(DS.ink3)
                }
            }
            .frame(width: 82, height: 82)

            VStack(alignment: .leading, spacing: 5) {
                Text("取名的方向")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DS.ink)
                Text(row.directionNote)
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(3)
                Text("名字里带这些五行的字，读起来也顺，就优先挑。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .card(padding: 14)
    }
}
