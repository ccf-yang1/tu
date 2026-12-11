import SwiftUI

/// Tab3 我的镜头
struct LensView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(store.data.lenses) { lens in
                        lensCard(lens)
                    }
                    chooseGuide
                    safetyCard
                    gearNote
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .background(DS.bg.ignoresSafeArea())
            .navigationTitle("我的镜头")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func lensCard(_ lens: LensItem) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lens.name).font(.system(size: 13.5, weight: .heavy)).foregroundColor(DS.txt)
                        Text("\(lens.nick) · \(lens.equiv)")
                            .font(.system(size: 10)).foregroundColor(DS.sub)
                    }
                    Spacer()
                    TagChip(text: lens.equiv, color: DS.amber)
                }
                Divider().overlay(DS.line)
                ForEach(Array(lens.specs.sorted(by: { $0.key < $1.key })), id: \.key) { k, v in
                    InfoRow(key: k, value: v)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("用它拍什么").font(.system(size: 11.5, weight: .bold)).foregroundColor(DS.green)
                ForEach(lens.use, id: \.self) { bullet($0, color: DS.green) }
                Text("记住三条").font(.system(size: 11.5, weight: .bold)).foregroundColor(DS.amber)
                    .padding(.top, 2)
                ForEach(lens.cards, id: \.self) { bullet($0, color: DS.amber) }
            }
            .padding(.top, 6)
        }
    }

    private func bullet(_ text: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text)
                .font(.system(size: 11))
                .foregroundColor(DS.txt)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 怎么选
    private var chooseGuide: some View {
        Card(title: "出门带哪支？一张表", dot: .red) {
            VStack(alignment: .leading, spacing: 0) {
                InfoRow(key: "人像/夜景", value: "小痰盂 f/1.8（等效80）", highlight: true)
                InfoRow(key: "风景/室内", value: "18-45 广角端（等效29）")
                InfoRow(key: "美食近摄", value: "18-45 MF 0.15m", highlight: true)
                InfoRow(key: "扫街抓拍", value: "18-45 35 端，看啥拍啥")
                InfoRow(key: "拿不准", value: "挂 18-45，特写再换")
            }
        }
    }

    private var safetyCard: some View {
        Card(title: "安全快门速查（等效焦距 ×\(String(format: "%.1f", store.data.crop))）", dot: .amber) {
            HStack(spacing: 6) {
                cell("18mm 端", store.data.safeShutter["18mm"] ?? "1/30s", "等效 29")
                cell("45mm 端", store.data.safeShutter["45mm"] ?? "1/80s", "等效 72")
                cell("小痰盂", store.data.safeShutter["50mm"] ?? "1/80s", "无 IS 更要稳")
            }
            NoticeBox(kind: .warn,
                      text: "小痰盂没有防抖：快门低于 1/80s 就找依托；18-45 开着 IS 可以再慢 2–3 档。")
        }
    }

    private func cell(_ k: String, _ v: String, _ n: String) -> some View {
        VStack(spacing: 3) {
            Text(k).font(.system(size: 9)).foregroundColor(DS.dim)
            Text(v).font(.system(size: 14, weight: .heavy)).foregroundColor(DS.amber)
            Text(n).font(.system(size: 8.5)).foregroundColor(DS.dim)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10).fill(DS.card2))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DS.line, lineWidth: 1))
    }

    private var gearNote: some View {
        NoticeBox(kind: .ok,
                  text: "器材速记：R50 = APS-C 2420 万 · 无机身防抖 · 识别人/动物/车辆；转接环装拆都要按释放钮，别斜拔。")
    }
}
