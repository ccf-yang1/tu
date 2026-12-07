import SwiftUI
import Foundation

// MARK: - 流式布局（标签自动换行）

struct FlowLayout: Layout {
    var spacing: CGFloat = 7
    var lineSpacing: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

// MARK: - 标签

enum TagTone {
    case plain, warning, green, gold

    var foreground: Color {
        switch self {
        case .plain: return DS.ink2
        case .warning: return DS.cinnabar
        case .green: return DS.bamboo
        case .gold: return DS.ochre
        }
    }

    var background: Color {
        switch self {
        case .plain: return DS.wash.opacity(0.55)
        case .warning: return Color(hex: 0xF7E4DC)
        case .green: return Color(hex: 0xE4EFE7)
        case .gold: return Color(hex: 0xF3EAD8)
        }
    }
}

struct TagChip: View {
    let text: String
    var tone: TagTone = .plain
    var selected = false
    var showsClose = false
    var action: (() -> Void)?

    var body: some View {
        let content = HStack(spacing: 4) {
            Text(text)
            if showsClose {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(selected ? Color(hex: 0xFBF7EC) : tone.foreground)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(selected ? DS.ink : tone.background)
        .clipShape(Capsule())
        .overlay(
            Capsule().stroke(selected ? DS.ink : DS.line, lineWidth: selected ? 0 : 1)
        )

        if let action {
            Button(action: action) { content }.buttonStyle(.plain)
        } else {
            content
        }
    }
}

struct PlainTag: View {
    let text: String
    var tone: TagTone = .plain

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundStyle(tone.foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tone.background)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

// MARK: - 版块标题

struct SectionHead: View {
    let title: String
    var note: String?
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            RoundedRectangle(cornerRadius: 2)
                .fill(DS.cinnabar)
                .frame(width: 3, height: 13)
            Text(title).font(.system(size: 13, weight: .semibold))
            if let note {
                Text(note).font(.system(size: 10)).foregroundStyle(DS.ink3)
            }
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing).font(.system(size: 10)).foregroundStyle(DS.ink3)
            }
        }
        .padding(.top, 4)
    }
}

// MARK: - 脉象行

struct PulseRow: View {
    let hit: SearchHit
    var showReason = false
    var favorite = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(hit.pulse.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(DS.ink)
                    Text(hit.pulse.pinyin)
                        .font(.system(size: 10))
                        .foregroundStyle(DS.ink3)
                    if favorite {
                        Image(systemName: "bookmark.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(DS.cinnabar)
                    }
                }
                Text(hit.pulse.oneLine)
                    .font(.system(size: 10.5))
                    .foregroundStyle(DS.ink2)

                if showReason && !hit.matchedTags.isEmpty {
                    Text("命中：" + hit.matchedTags.prefix(4).joined(separator: " · "))
                        .font(.system(size: 9.5))
                        .foregroundStyle(DS.ochre)
                        .padding(.top, 1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DS.ink3.opacity(0.6))
                .padding(.top, 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous)
                .stroke(DS.line, lineWidth: 1)
        )
    }
}

// MARK: - 指感波形

/// 用几条正弦拼出的示意波形：只表达快慢、强弱、浮沉与停顿，不是真实脉搏。
struct PulseWave: View {
    let pulse: Pulse

    private var profile: (beats: CGFloat, amplitude: CGFloat, baseline: CGFloat, sharpness: CGFloat, gap: Bool, rough: Bool) {
        var beats: CGFloat = 8
        var amplitude: CGFloat = 0.55
        var baseline: CGFloat = 0.52
        var sharpness: CGFloat = 1
        var gap = false
        var rough = false

        switch pulse.group {
        case "position": baseline = pulse.id == "chen" ? 0.7 : (pulse.id == "fu_deep" ? 0.82 : 0.34)
        case "rate":
            beats = pulse.id == "chi" ? 5 : (pulse.id == "huan" ? 7 : (pulse.id == "ji" ? 14 : 11))
        case "force":
            if pulse.id == "xu" { amplitude = 0.35 }
            if pulse.id == "wei" { amplitude = 0.18 }
            if pulse.id == "san" { amplitude = 0.3; rough = true }
        case "rhythm":
            gap = true
            beats = 8
        default:
            break
        }

        switch pulse.id {
        case "hong": amplitude = 0.92
        case "xi": amplitude = 0.26
        case "ru": amplitude = 0.3; baseline = 0.38
        case "kou": amplitude = 0.55
        case "hua": amplitude = 0.62
        case "se": amplitude = 0.42; rough = true
        case "xian", "jin": sharpness = 3.2
        case "jin": amplitude = 0.6
        case "cu": beats = 12; gap = true
        case "jie": beats = 6; gap = true
        case "dai": beats = 6; gap = true
        case "duan": beats = 6; amplitude = 0.4
        default: break
        }

        return (beats, amplitude, baseline, sharpness, gap, rough)
    }

    var body: some View {
        Canvas { context, size in
            let p = profile
            let midY = size.height * p.baseline

            // 三条参考线：浮 / 中 / 沉
            for (index, ratio) in ([0.28, 0.52, 0.78] as [CGFloat]).enumerated() {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: size.height * ratio))
                line.addLine(to: CGPoint(x: size.width, y: size.height * ratio))
                let dashed = StrokeStyle(lineWidth: 0.8, dash: [3, 4])
                context.stroke(line, with: .color(DS.line.opacity(index == 1 ? 0.9 : 0.6)), style: dashed)
            }

            var path = Path()
            var started = false
            let beatWidth = size.width / p.beats

            var x: CGFloat = 0
            while x <= size.width {
                let beatIndex = Int(x / beatWidth)
                let inBeat = (x - CGFloat(beatIndex) * beatWidth) / beatWidth

                // 结、代、促：每 4 拍停一次，画成缺口
                let skip = p.gap && beatIndex % 4 == 3 && inBeat < 0.55
                if skip {
                    started = false
                    x += 1
                    continue
                }

                let phase = (x / beatWidth) * 2 * .pi
                var wave = sin(phase)
                if p.sharpness > 1 {
                    wave = CGFloat(tanh(Double(wave * p.sharpness)) / tanh(Double(p.sharpness)))
                }
                var y = midY - wave * size.height * p.amplitude * 0.34
                if p.rough {
                    y += sin(phase * 5.3) * size.height * 0.035
                }
                // 芤脉：中间空，双峰之间下陷
                if pulse.id == "kou" {
                    y += cos(phase * 2) * size.height * 0.06
                }

                let point = CGPoint(x: x, y: y)
                if started {
                    path.addLine(to: point)
                } else {
                    path.move(to: point)
                    started = true
                }
                x += 1
            }

            context.stroke(path, with: .color(DS.cinnabar), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        .frame(height: 96)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(DS.card)
        .clipShape(RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous)
                .stroke(DS.line, lineWidth: 1)
        )
    }
}

// MARK: - 提示条

struct NoteBox: View {
    let text: String
    var tone: TagTone = .plain

    var body: some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundStyle(tone == .warning ? Color(hex: 0x8E3F2C) : DS.ink2)
            .lineSpacing(2)
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone == .warning ? DS.dangerBg : DS.wash.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusS, style: .continuous)
                    .stroke(tone == .warning ? Color(hex: 0xEBCFC2) : DS.line, lineWidth: 1)
            )
    }
}
