import SwiftUI

/// Tab1 拍摄台：今日建议 + 旅行拍人场景库
struct DeskView: View {
    @EnvironmentObject private var store: Store
    @State private var query = ""
    @State private var showChecklist = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    todayCard
                    searchField
                    if query.isEmpty {
                        ForEach(store.data.groups) { group in
                            groupSection(group)
                        }
                    } else {
                        resultSection
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .background(DS.bg.ignoresSafeArea())
            .navigationTitle("拍摄台")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { SceneDetailView(sceneID: $0) }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showChecklist = true
                    } label: {
                        Label("清单", systemImage: "checklist")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
            }
            .sheet(isPresented: $showChecklist) { ChecklistView() }
        }
    }

    // MARK: 今日建议

    private var todayCard: some View {
        let hour = Calendar.current.component(.hour, from: Date())
        let scene = store.todayScene(hour: hour)
        return VStack(alignment: .leading, spacing: 10) {
            ViewfinderCard(
                tag: "SHOOTING DESK",
                title: todayTitle(hour),
                subtitle: store.todayHint(hour: hour)
            )
            if let s = scene {
                NavigationLink(value: s.id) {
                    HStack {
                        Text("现在适合：\(s.name)")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(DS.amber)
                        Spacer()
                        Text("\(s.aperture) · \(s.shutter)")
                            .font(.system(size: 10))
                            .foregroundColor(DS.sub)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10)).foregroundColor(DS.dim)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(DS.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func todayTitle(_ hour: Int) -> String {
        switch hour {
        case 5..<8: return "清晨黄金光，出去拍日出"
        case 8..<11: return "上午柔光正好，拍人最舒服"
        case 11..<14: return "正午顶光，用点巧劲再拍"
        case 14..<17: return "下午斜光，立体感的好时段"
        case 17..<19: return "黄金时刻，逆光人像就趁现在"
        case 19..<21: return "蓝调时刻，天蓝灯暖的 20 分钟"
        default: return "夜场了，大光圈 + 借光走起"
        }
    }

    // MARK: 搜索

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12)).foregroundColor(DS.dim)
            TextField("搜场景或关键词，如「夕阳」「雾」「古镇」", text: $query)
                .font(.system(size: 12))
                .foregroundColor(DS.txt)
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13)).foregroundColor(DS.dim)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(DS.card2))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(DS.line, lineWidth: 1))
    }

    private var resultSection: some View {
        let hits = store.searchScenes(query)
        return Group {
            if hits.isEmpty {
                Card {
                    VStack(spacing: 8) {
                        Text("🔍").font(.system(size: 30))
                        Text("没找到「\(query)」相关场景")
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(DS.txt)
                        Text("试试：夕阳、雾、雨、古镇、雪山、夜景、星空")
                            .font(.system(size: 10.5)).foregroundColor(DS.sub)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                }
            } else {
                Card(title: "搜索结果 \(hits.count) 个场景", dot: .amber) {
                    VStack(spacing: 0) {
                        ForEach(hits) { s in
                            NavigationLink(value: s.id) { SceneRow(scene: s) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: 分组

    private func groupSection(_ group: SceneGroup) -> some View {
        let scenes = store.scenes(in: group.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(group.name).font(.system(size: 13, weight: .bold)).foregroundColor(DS.txt)
                Text("\(scenes.count) 场景").font(.system(size: 10)).foregroundColor(DS.dim)
                Spacer()
                Text(group.desc).font(.system(size: 9.5)).foregroundColor(DS.dim)
                    .lineLimit(1)
            }
            Card {
                VStack(spacing: 0) {
                    ForEach(scenes) { s in
                        NavigationLink(value: s.id) { SceneRow(scene: s) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
