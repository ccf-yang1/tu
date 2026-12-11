import SwiftUI

/// 深色取景器主题
enum DS {
    static let bg      = Color(red: 0.090, green: 0.094, blue: 0.110)
    static let card    = Color(red: 0.114, green: 0.125, blue: 0.145)
    static let card2   = Color(red: 0.141, green: 0.153, blue: 0.176)
    static let line    = Color(red: 0.227, green: 0.243, blue: 0.275)
    static let txt     = Color(red: 0.910, green: 0.902, blue: 0.878)
    static let sub     = Color(red: 0.604, green: 0.600, blue: 0.561)
    static let dim     = Color(red: 0.420, green: 0.416, blue: 0.384)
    static let red     = Color(red: 0.827, green: 0.251, blue: 0.184)
    static let redSoft = Color(red: 1.000, green: 0.541, blue: 0.459)
    static let amber   = Color(red: 0.910, green: 0.639, blue: 0.239)
    static let amberSoft = Color(red: 0.929, green: 0.851, blue: 0.682)
    static let green   = Color(red: 0.357, green: 0.663, blue: 0.478)
    static let greenSoft = Color(red: 0.663, green: 0.847, blue: 0.729)
    static let blue    = Color(red: 0.353, green: 0.561, blue: 0.816)
    static let blueSoft  = Color(red: 0.725, green: 0.824, blue: 0.933)
}

enum DotColor { case red, amber, green, blue }

/// 卡片容器
struct Card<Content: View>: View {
    var title: String?
    var dot: DotColor = .red
    @ViewBuilder var content: Content

    var dotColor: Color {
        switch dot { case .red: DS.red; case .amber: DS.amber; case .green: DS.green; case .blue: DS.blue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 2).fill(dotColor).frame(width: 7, height: 7)
                    Text(title).font(.system(size: 13, weight: .bold)).foregroundColor(DS.txt)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 14).fill(DS.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DS.line, lineWidth: 1))
    }
}

/// 参数行
struct InfoRow: View {
    let key: String
    let value: String
    var highlight: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(key)
                .font(.system(size: 11))
                .foregroundColor(DS.dim)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, weight: highlight ? .bold : .semibold))
                .foregroundColor(highlight ? DS.amber : DS.txt)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5.5)
        .overlay(alignment: .bottom) {
            Rectangle().fill(DS.line.opacity(0.55)).frame(height: 0.7)
        }
    }
}

/// 曝光参数三格
struct ParamCells: View {
    let aperture: String
    let shutter: String
    let iso: String
    let note: String

    var body: some View {
        HStack(spacing: 6) {
            cell("光圈", aperture)
            cell("快门", shutter)
            cell("ISO", iso)
        }
    }

    private func cell(_ k: String, _ v: String) -> some View {
        VStack(spacing: 3) {
            Text(k).font(.system(size: 9)).foregroundColor(DS.dim)
            Text(v).font(.system(size: 14, weight: .heavy)).foregroundColor(DS.amber)
                .lineLimit(2).multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
            Text(note).font(.system(size: 8.5)).foregroundColor(DS.dim)
                .lineLimit(2).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10).fill(DS.card2))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DS.line, lineWidth: 1))
    }
}

/// 取景器头卡
struct ViewfinderCard: View {
    let tag: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tag)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(DS.amber)
                .tracking(2)
            Text(title)
                .font(.system(size: 17, weight: .heavy))
                .foregroundColor(DS.txt)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundColor(DS.sub)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(colors: [Color(red: 0.17, green: 0.20, blue: 0.25),
                                    Color(red: 0.10, green: 0.12, blue: 0.15)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16).stroke(Color(red: 0.20, green: 0.23, blue: 0.27), lineWidth: 1)
        )
        .overlay(alignment: .topLeading) { corner(.topLeft) }
        .overlay(alignment: .topTrailing) { corner(.topRight) }
        .overlay(alignment: .bottomLeading) { corner(.bottomLeft) }
        .overlay(alignment: .bottomTrailing) { corner(.bottomRight) }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func corner(_ c: UIRectCorner) -> some View {
        CornerBracket(corner: c)
            .padding(7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignmentFor(c))
    }

    private func alignmentFor(_ c: UIRectCorner) -> Alignment {
        switch c {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        default: .bottomTrailing
        }
    }
}

struct CornerBracket: View {
    let corner: UIRectCorner

    var body: some View {
        Rectangle()
            .stroke(DS.amber.opacity(0.75), lineWidth: 2)
            .frame(width: 14, height: 14)
            .clipShape(cornerShape)
    }

    private var cornerShape: some Shape {
        UnevenRoundedRectangle(
            topLeadingRadius: corner == .topLeft ? 4 : 0,
            bottomLeadingRadius: corner == .bottomLeft ? 4 : 0,
            bottomTrailingRadius: corner == .bottomRight ? 4 : 0,
            topTrailingRadius: corner == .topRight ? 4 : 0
        )
    }
}

/// 场景行
struct SceneRow: View {
    let scene: TravelScene

    var body: some View {
        HStack(spacing: 10) {
            Text(scene.icon)
                .font(.system(size: 17))
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 9).fill(DS.card2))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(DS.line, lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(scene.name).font(.system(size: 12.5, weight: .bold)).foregroundColor(DS.txt)
                Text("\(scene.aperture) · \(scene.shutter) · \(scene.iso)")
                    .font(.system(size: 9.5)).foregroundColor(DS.sub)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(DS.dim)
        }
        .padding(.vertical, 7)
    }
}

/// 提示 / 警示框
struct NoticeBox: View {
    enum Kind { case tip, warn, ok }
    let kind: Kind
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10.5))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(bgColor.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(bgColor.opacity(0.45), lineWidth: 1))
            .foregroundColor(textColor)
    }

    private var bgColor: Color {
        switch kind { case .tip: DS.amber; case .warn: DS.red; case .ok: DS.green }
    }
    private var textColor: Color {
        switch kind { case .tip: DS.amberSoft; case .warn: DS.redSoft; case .ok: DS.greenSoft }
    }
}

/// 小标签
struct TagChip: View {
    let text: String
    var color: Color = DS.sub

    var body: some View {
        Text(text)
            .font(.system(size: 10))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8).fill(DS.card2))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(DS.line, lineWidth: 1))
            .foregroundColor(color)
    }
}
