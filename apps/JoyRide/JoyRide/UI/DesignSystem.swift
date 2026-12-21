import SwiftUI

/// 设计令牌集中在这里，颜色/圆角/间距只从这里取。
enum DS {
    static let background = Color(red: 0.043, green: 0.047, blue: 0.059)
    static let panel = Color(red: 0.078, green: 0.086, blue: 0.106)
    static let line = Color.white.opacity(0.08)
    static let text = Color(red: 0.949, green: 0.957, blue: 0.973)
    static let textSecondary = Color(red: 0.659, green: 0.690, blue: 0.749)
    static let accent = Color(red: 1.0, green: 0.706, blue: 0.329)   // 暖橙，呼应「兜风」
    static let danger = Color(red: 1.0, green: 0.373, blue: 0.341)

    static let radiusM: CGFloat = 14
    static let radiusL: CGFloat = 22
    static let gap: CGFloat = 16

    static func color(_ rgb: (Double, Double, Double)) -> Color {
        Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
}
