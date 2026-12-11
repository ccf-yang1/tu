import SwiftUI

/// 场景详情：条件 → 曝光 → 对焦 → 姿势 → 要点 → 翻车
struct SceneDetailView: View {
    @EnvironmentObject private var store: Store
    let sceneID: String

    var body: some View {
        Group {
            if let s = store.scene(id: sceneID) { content(s) } else { Text("场景不存在") }
        }
        .background(DS.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(_ s: TravelScene) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ViewfinderCard(
                    tag: "\(s.icon) TRAVEL SCENE",
                    title: s.name,
                    subtitle: s.condition
                )

                Card(title: "曝光起点（往哪调）", dot: .amber) {
                    ParamCells(aperture: s.aperture, shutter: s.shutter, iso: s.iso, note: s.pnote)
                }

                Card(title: "镜头与对焦", dot: .red) {
                    InfoRow(key: "镜头", value: s.lens)
                    InfoRow(key: "对焦", value: s.focus)
                }

                Card(title: "姿势与站位", dot: .green) {
                    Text(s.pose)
                        .font(.system(size: 11.5))
                        .foregroundColor(DS.txt)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "出片要点", dot: .blue) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(s.tips.enumerated()), id: \.offset) { i, t in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(i + 1)")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundColor(DS.blue)
                                    .frame(width: 16, height: 16)
                                    .background(Circle().fill(DS.blue.opacity(0.15)))
                                Text(t)
                                    .font(.system(size: 11))
                                    .foregroundColor(DS.txt)
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                Card(title: "常见翻车与补救", dot: .red) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(s.pitfalls, id: \.self) { p in
                            InfoRow(key: "翻车", value: p)
                        }
                    }
                }

                Card(title: "换这些词也能搜到", dot: .amber) {
                    FlowChips(tags: s.tags)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    store.toggleFavorite(s.id)
                } label: {
                    Image(systemName: store.isFav(s.id) ? "heart.fill" : "heart")
                        .foregroundColor(store.isFav(s.id) ? DS.red : DS.sub)
                }
            }
        }
        .navigationTitle(s.name)
    }
}

/// 简易流式标签
struct FlowChips: View {
    let tags: [String]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(tags, id: \.self) { TagChip(text: $0) }
        }
    }
}
