import SwiftUI

/// 设计令牌：米纸、朱砂、竹青、赭石。颜色只从这里取。
enum DS {
    static let paper = Color(hex: 0xF6F0E3)
    static let card = Color(hex: 0xFFFCF4)
    static let ink = Color(hex: 0x22302A)
    static let ink2 = Color(hex: 0x5C6A60)
    static let ink3 = Color(hex: 0x8C8576)
    static let cinnabar = Color(hex: 0xB2402C)
    static let bamboo = Color(hex: 0x4E7A63)
    static let ochre = Color(hex: 0xA9743F)
    static let line = Color(hex: 0xE6DAC3)
    static let lineSoft = Color(hex: 0xEFE6D4)
    static let wash = Color(hex: 0xEFE5D3)
    static let gold = Color(hex: 0xB08A45)
    static let dangerBg = Color(hex: 0xFBF0EA)

    static let radiusS: CGFloat = 10
    static let radiusM: CGFloat = 14
    static let radiusL: CGFloat = 20
    static let pad: CGFloat = 18
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension Font {
    /// 标题用宋体感（系统 serif），正文保持系统黑体，读起来更像书。
    static func serifTitle(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

/// 常用修饰：卡片底、细边、圆角。
struct CardBackground: ViewModifier {
    var padding: CGFloat = 14
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(DS.card)
            .clipShape(RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.radiusM, style: .continuous)
                    .stroke(DS.line, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 14) -> some View {
        modifier(CardBackground(padding: padding))
    }
}
