import SwiftUI

struct BasicsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                fourDimensions
                positionSection
                fingerSection
                rateSection
                pingMaiSection
                mistakeSection
                diffSection
                footer
            }
            .padding(.horizontal, DS.pad)
            .padding(.bottom, 24)
        }
        .background(DS.paper)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("把脉基础")
                    .font(.serifTitle(26))
                    .foregroundStyle(DS.ink)
                Text("先弄明白，三根手指在摸什么")
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
            }
            Spacer()
            NavigationLink {
                AboutView()
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(DS.ink2)
                    .padding(6)
            }
        }
        .padding(.top, 8)
    }

    // MARK: 四维度

    private var fourDimensions: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "四个维度", note: "任何脉，都先拆成这四件事")
            HStack(spacing: 8) {
                dimension("位", "浮 / 沉", "脉动在哪一层", DS.cinnabar)
                dimension("数", "迟 / 数", "一息跳几下", DS.ochre)
            }
            HStack(spacing: 8) {
                dimension("力", "虚 / 实", "按下去有没有劲", DS.bamboo)
                dimension("形", "滑 / 弦 / 紧", "指下的形状与手感", DS.gold)
            }
            NoteBox(text: "先说位置，再说快慢，再说力量，最后说形状。四步走完，脉名多半就出来了。")
        }
    }

    private func dimension(_ mark: String, _ name: String, _ desc: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Text(mark)
                .font(.serifTitle(18))
                .foregroundStyle(color)
                .frame(width: 24, height: 24)
                .background(color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(DS.ink)
                Text(desc).font(.system(size: 9.5)).foregroundStyle(DS.ink3)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 11)
    }

    // MARK: 寸关尺

    private var positionSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "寸关尺", note: "左右手各三部，共六部")
            HStack(spacing: 8) {
                handCard(title: "左手", note: "心 · 肝 · 肾",
                         rows: [("寸", "心 / 小肠"), ("关", "肝 / 胆"), ("尺", "肾 / 膀胱")])
                handCard(title: "右手", note: "肺 · 脾 · 命门",
                         rows: [("寸", "肺 / 大肠"), ("关", "脾 / 胃"), ("尺", "肾（命门）/ 三焦")])
            }
            NoteBox(text: "高骨（桡骨茎突）内侧定为「关」，关前为寸，关后为尺。先定关，再布寸尺。")
        }
    }

    private func handCard(title: String, note: String, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(DS.ink)
                Text(note).font(.system(size: 8.5)).foregroundStyle(DS.ink3)
            }
            ForEach(rows, id: \.0) { row in
                HStack(spacing: 6) {
                    Text(row.0)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(DS.cinnabar)
                        .frame(width: 15, height: 15)
                        .background(DS.wash)
                        .clipShape(Circle())
                    Text(row.1)
                        .font(.system(size: 9.5))
                        .foregroundStyle(DS.ink2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.9)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 11)
    }

    // MARK: 布指与力度

    private var fingerSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "布指与力度", note: "三指齐按，指目触脉")
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 18) {
                    finger("食指", "寸", 0.55)
                    finger("中指", "关", 0.75)
                    finger("无名指", "尺", 0.95)
                }
                Divider().background(DS.line)
                VStack(alignment: .leading, spacing: 5) {
                    Text("举 · 按 · 寻").font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.ink)
                    HStack(spacing: 6) {
                        layer("举", "轻触皮肤", "0–3 分力", DS.cinnabar)
                        layer("按", "按至肌肉", "3–6 分力", DS.ochre)
                        layer("寻", "推至筋骨", "6–9 分力", DS.bamboo)
                    }
                }
            }
            .card()
            NoteBox(text: "手指要竖着按，用指目（指尖最敏感处）；三指之间留一点缝，别叠在一起。")
        }
    }

    private func finger(_ name: String, _ spot: String, _ offset: CGFloat) -> some View {
        VStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 4)
                .fill(DS.ink.opacity(0.82))
                .frame(width: 13, height: 46 - offset * 10)
            Text(spot)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(DS.cinnabar)
            Text(name).font(.system(size: 8.5)).foregroundStyle(DS.ink3)
        }
    }

    private func layer(_ name: String, _ whereText: String, _ force: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
            Text(whereText).font(.system(size: 9)).foregroundStyle(DS.ink2)
            Text(force).font(.system(size: 8.5)).foregroundStyle(DS.ink3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    // MARK: 至数

    private var rateSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "至数", note: "一息（一次呼吸）跳几下")
            VStack(alignment: .leading, spacing: 10) {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        rateBlock("迟", "＜4 至", geo.size.width * 0.28, DS.bamboo)
                        rateBlock("平", "4–5 至", geo.size.width * 0.24, DS.ink2)
                        rateBlock("数", "＞5 至", geo.size.width * 0.28, DS.cinnabar)
                        rateBlock("疾", "＞7 至", geo.size.width * 0.20, DS.cinnabar.opacity(0.75))
                    }
                    .frame(width: geo.size.width)
                }
                .frame(height: 44)

                HStack {
                    Text("成人静息约 60–90 次/分").font(.system(size: 9.5)).foregroundStyle(DS.ink3)
                    Spacer()
                    Text("一息四至为平脉").font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.cinnabar)
                }
                Text("数脉是一息五至以上（约 >90 次/分），疾脉是一息七至以上（约 >120 次/分）。运动、发热、紧张都会让脉变快，先排除这些。")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(2)
            }
            .card()
        }
    }

    private func rateBlock(_ name: String, _ range: String, _ width: CGFloat, _ color: Color) -> some View {
        VStack(spacing: 3) {
            Text(name).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            Text(range).font(.system(size: 8.5)).foregroundStyle(.white.opacity(0.9))
        }
        .frame(width: width)
        .frame(height: 40)
        .background(color)
        .overlay(Rectangle().stroke(DS.card, lineWidth: 1))
    }

    // MARK: 平脉

    private var pingMaiSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "什么算正常", note: "平脉三有")
            HStack(spacing: 8) {
                pingCard("有胃", "从容和缓", "不快不慢，节律均匀")
                pingCard("有神", "柔和有力", "不硬不软，按之有神")
                pingCard("有根", "尺部有力", "沉取仍能摸到")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("诊脉四条").font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.ink)
                Text("① 先静坐 5 分钟，别刚爬完楼 ② 手臂与心脏同高，手腕下垫个小枕 ③ 每手不少于 1 分钟，两手共 3–5 分钟 ④ 避开刚吃完饭、刚喝完酒、情绪激动时")
                    .font(.system(size: 10))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(2.5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 12)
        }
    }

    private func pingCard(_ title: String, _ main: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.serifTitle(14)).foregroundStyle(DS.ink)
            Text(main).font(.system(size: 9.5, weight: .medium)).foregroundStyle(DS.cinnabar)
            Text(note).font(.system(size: 8.5)).foregroundStyle(DS.ink3).lineSpacing(1.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }

    // MARK: 误区

    private var mistakeSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "三个常见误区")
            VStack(alignment: .leading, spacing: 10) {
                mistake("摸到跳，不等于有病", "瘦人、夏天、运动后脉偏浮偏快，都属正常。要看有没有伴随症状。")
                mistake("一个症状，对不上一个脉", "头晕可见于弦、滑、细、虚等多种脉。脉只是线索，不是结论。")
                mistake("手表心率代替不了把脉", "心率只等于「至数」，摸不出浮沉、虚实、滑涩。")
            }
            .card()
        }
    }

    private func mistake(_ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("×")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(DS.cinnabar)
                .frame(width: 16, height: 16)
                .background(Color(hex: 0xF7E4DC))
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.ink)
                Text(body).font(.system(size: 9.5)).foregroundStyle(DS.ink2).lineSpacing(1.8)
            }
        }
    }

    // MARK: 相似脉

    private var diffSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "最容易混的几组", note: "对比着记，比背定义快")
            VStack(spacing: 0) {
                diffRow("浮 vs 沉", "浮：轻搭就有；沉：重按才得", "一层皮，一层骨")
                Divider().background(DS.lineSoft)
                diffRow("迟 vs 数", "迟：一息不足四至；数：五至以上", "慢与快")
                Divider().background(DS.lineSoft)
                diffRow("虚 vs 实", "虚：按之空软；实：按之有力", "没劲与有劲")
                Divider().background(DS.lineSoft)
                diffRow("滑 vs 涩", "滑：如珠走盘；涩：如刀刮竹", "顺与涩")
                Divider().background(DS.lineSoft)
                diffRow("弦 vs 紧", "弦：如按琴弦，端直；紧：如按绳索，绷急", "张力与弹跳")
            }
            .card(padding: 0)
        }
    }

    private func diffRow(_ pair: String, _ detail: String, _ hint: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(pair)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.ink)
                .frame(width: 74, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(detail).font(.system(size: 9.5)).foregroundStyle(DS.ink2).lineSpacing(1.6)
                Text(hint).font(.system(size: 8.5)).foregroundStyle(DS.ink3)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            NavigationLink {
                AboutView()
            } label: {
                Text("关于 · 内容来源与免责")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DS.ink2)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(DS.card)
                    .clipShape(RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous)
                            .stroke(DS.line, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Text("本页内容依据《中医诊断学》《脉经》《濒湖脉学》整理，仅作科普。")
                .font(.system(size: 9))
                .foregroundStyle(DS.ink3)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }
}
