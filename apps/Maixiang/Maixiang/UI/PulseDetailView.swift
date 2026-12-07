import SwiftUI

struct PulseDetailView: View {
    let pulse: Pulse
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                feeling
                classic
                mainIndication
                patterns
                foods
                difference
                warningBox
                disclaimer
            }
            .padding(.horizontal, DS.pad)
            .padding(.bottom, 30)
        }
        .background(DS.paper)
        .navigationTitle(pulse.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    model.toggleFavorite(pulse)
                } label: {
                    Image(systemName: model.isFavorite(pulse) ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(model.isFavorite(pulse) ? DS.cinnabar : DS.ink2)
                }
            }
        }
    }

    // MARK: 头图

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(pulse.name)
                    .font(.system(size: 32, weight: .semibold, design: .serif))
                    .foregroundStyle(Color(hex: 0xF7F2E6))
                Text(pulse.pinyin)
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: 0xC9C2AF))
                Spacer()
                Text(groupName)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Color(hex: 0xE8DFC9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .stroke(Color(hex: 0x6C7A6E), lineWidth: 1)
                    )
            }
            Text(pulse.oneLine)
                .font(.system(size: 12))
                .foregroundStyle(Color(hex: 0xD8D0BC))
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(DS.ink)
        .clipShape(RoundedRectangle(cornerRadius: DS.radiusL, style: .continuous))
    }

    // MARK: 指感

    private var feeling: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "指下是什么样", note: "示意 · 非真实波形")
            PulseWave(pulse: pulse)
            Text(pulse.feature)
                .font(.system(size: 11))
                .foregroundStyle(DS.ink2)
                .lineSpacing(3)
        }
    }

    // MARK: 古籍

    private var classic: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("脉象特征")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DS.ink)
            HStack(alignment: .top, spacing: 9) {
                Rectangle()
                    .fill(DS.cinnabar.opacity(0.7))
                    .frame(width: 2)
                Text(pulse.classic)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink2)
                    .lineSpacing(2.5)
            }
            .padding(.vertical, 4)
        }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(DS.wash.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous))
    }

    // MARK: 主病

    private var mainIndication: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHead(title: "主病", note: "先看表里，再看虚实")
            Text(pulse.main)
                .font(.system(size: 12))
                .foregroundStyle(DS.ink)
                .lineSpacing(3)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(pulse.tags, id: \.self) { tag in
                    PlainTag(text: tag, tone: tagTone(tag))
                }
            }
            if !pulse.symptoms.isEmpty {
                Text("常见伴随：" + pulse.symptoms.joined(separator: "、"))
                    .font(.system(size: 9.5))
                    .foregroundStyle(DS.ink3)
                    .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 证型

    private var patterns: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "常见证型", note: "\(pulse.patterns.count) 个", trailing: "方药只列方名与组成")
            ForEach(Array(pulse.patterns.enumerated()), id: \.element.id) { index, pattern in
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(pattern.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.ink)
                        Spacer()
                        Text("证型 \(index + 1)")
                            .font(.system(size: 9))
                            .foregroundStyle(DS.ink3)
                    }
                    kv("症状", pattern.signs)
                    kv("治法", pattern.method)
                    kv("方药", pattern.formula)
                    kv("组成", pattern.herbs)
                    if !pattern.note.isEmpty {
                        Text(pattern.note)
                            .font(.system(size: 9.5))
                            .foregroundStyle(DS.ochre)
                            .lineSpacing(2)
                            .padding(.top, 1)
                    }
                }
                .card()
            }
        }
    }

    private func kv(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(key)
                .font(.system(size: 9.5))
                .foregroundStyle(DS.ink3)
                .frame(width: 30, alignment: .leading)
            Text(value)
                .font(.system(size: 10.5))
                .foregroundStyle(DS.ink2)
                .lineSpacing(2)
        }
    }

    // MARK: 食疗

    private var foods: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "食疗参考", note: "\(pulse.foods.count) 条", trailing: "药食同源，辨证选用")
            ForEach(pulse.foods) { food in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(food.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(DS.ink)
                        PlainTag(text: food.forWhat, tone: .green)
                        Spacer()
                    }
                    kv("食材", food.items)
                    kv("做法", food.how)
                    HStack(alignment: .top, spacing: 8) {
                        Text("忌")
                            .font(.system(size: 9.5))
                            .foregroundStyle(DS.cinnabar)
                            .frame(width: 30, alignment: .leading)
                        Text(food.avoid)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color(hex: 0x8E3F2C))
                            .lineSpacing(2)
                    }
                }
                .card()
            }
        }
    }

    // MARK: 鉴别

    private var difference: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHead(title: "相近脉鉴别")
            Text(pulse.diff)
                .font(.system(size: 11))
                .foregroundStyle(DS.ink2)
                .lineSpacing(3)
            let neighbours = model.engine?.neighbouringPulses(of: pulse) ?? []
            if !neighbours.isEmpty {
                FlowLayout(spacing: 7, lineSpacing: 7) {
                    ForEach(neighbours) { other in
                        NavigationLink(value: other) {
                            Text("\(other.name) ›")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(DS.cinnabar)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(DS.card)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(DS.line, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 危候

    private var warningBox: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundStyle(DS.cinnabar)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("什么时候要立刻就医")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x8E3F2C))
                Text(pulse.warning)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color(hex: 0x8E3F2C))
                    .lineSpacing(2.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(DS.dangerBg)
        .clipShape(RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous)
                .stroke(Color(hex: 0xEBCFC2), lineWidth: 1)
        )
    }

    private var disclaimer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("以上内容仅作中医科普，不构成诊断或处方建议。")
            Text("方剂含处方药，请勿自行抓服；用药请由执业中医师面诊后决定。")
        }
        .font(.system(size: 9))
        .foregroundStyle(DS.ink3)
        .lineSpacing(2)
        .padding(.top, 4)
    }

    private var groupName: String {
        model.engine?.group(id: pulse.group)?.name ?? ""
    }

    private func tagTone(_ tag: String) -> TagTone {
        if tag == "危候" { return .warning }
        if ["虚证", "气虚", "血虚", "阳虚", "阴虚", "气血虚"].contains(tag) { return .green }
        if ["热证", "实热", "表证"].contains(tag) { return .warning }
        if ["痰湿", "湿证", "寒证"].contains(tag) { return .gold }
        return .plain
    }
}
