import SwiftUI

struct CandidatesView: View {
    let row: BaziRow
    @EnvironmentObject private var model: AppModel
    @State private var page = 0

    private var maleAll: [NameEntry] { model.candidates(for: row, sex: "男") }
    private var femaleAll: [NameEntry] { model.candidates(for: row, sex: "女") }

    private var remaining: Int {
        max(0, maleAll.count + femaleAll.count - 8)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                tip

                SectionLabel(title: "男名候选", trailing: "共 \(maleAll.count) 个 · 先看 4 个")
                ForEach(pageItems(maleAll)) { entry in
                    NavigationLink(value: Route.detail(entry)) {
                        NameRow(
                            entry: entry,
                            surname: model.surname,
                            favorite: model.isNameFavorite(entry.id),
                            onFav: { model.toggleName(entry.id) }
                        )
                    }
                    .buttonStyle(.plain)
                }

                SectionLabel(title: "女名候选", trailing: "共 \(femaleAll.count) 个 · 先看 4 个")
                    .padding(.top, 4)
                ForEach(pageItems(femaleAll)) { entry in
                    NavigationLink(value: Route.detail(entry)) {
                        NameRow(
                            entry: entry,
                            surname: model.surname,
                            favorite: model.isNameFavorite(entry.id),
                            onFav: { model.toggleName(entry.id) }
                        )
                    }
                    .buttonStyle(.plain)
                }

                GhostButton(title: "换一批 · 还有 \(remaining) 个匹配", icon: "arrow.triangle.2.circlepath") {
                    page += 1
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                .padding(.top, 2)

                NavigationLink(value: Route.elementPick(row.wanted.first ?? "金")) {
                    HStack(spacing: 7) {
                        Image(systemName: "book.closed").font(.system(size: 14))
                        Text("按五行自己挑").font(.system(size: 14.5, weight: .medium))
                    }
                    .foregroundStyle(DS.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.card))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DS.line2, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)

                Text("匹配按字的五行倾向，不含生辰八字合盘。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 96)
        }
        .background(DS.bg)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("名字候选")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
    }

    private var tip: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 13))
                .foregroundStyle(DS.accent)
                .padding(.top, 1)
            Text("这一盘宜「\(row.direction)」。名字库 \(model.names.count) 个里有 \(maleAll.count + femaleAll.count) 个命中，先挑 4 男 4 女给你看。")
                .font(.system(size: 11.5))
                .foregroundStyle(Color(hex: 0x7A4636))
                .lineSpacing(3)
            Spacer(minLength: 0)
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous).fill(DS.accentSoft)
        )
    }

    private var bottomBar: some View {
        HStack(spacing: 9) {
            Button {
                model.toggleMoment(row.id)
            } label: {
                Image(systemName: model.isMomentFavorite(row.id) ? "heart.fill" : "heart")
                    .font(.system(size: 19))
                    .foregroundStyle(model.isMomentFavorite(row.id) ? DS.accent : DS.ink2)
                    .frame(width: 46, height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.card)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DS.line2, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Button {
                model.toggleMoment(row.id)
            } label: {
                Text(model.isMomentFavorite(row.id) ? "已收藏这一刻" : "收藏这一刻")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.isMomentFavorite(row.id) ? DS.accent : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(model.isMomentFavorite(row.id) ? DS.card : DS.accent)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(model.isMomentFavorite(row.id) ? DS.accent.opacity(0.4) : Color.clear, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(DS.bg.opacity(0.96))
    }

    private func pageItems(_ all: [NameEntry]) -> [NameEntry] {
        guard !all.isEmpty else { return [] }
        let size = min(4, all.count)
        let start = (page * 4) % all.count
        var out: [NameEntry] = []
        for i in 0..<size {
            out.append(all[(start + i) % all.count])
        }
        return out
    }
}
