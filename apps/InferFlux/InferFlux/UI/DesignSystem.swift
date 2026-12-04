import SwiftUI

/// 设计令牌。配色对齐 InferFlux 网页版：深蓝黑底、蓝主强调、青/琥珀作辅助语义色。
enum DS {
    static let bg        = Color(hex: 0x0d1117)
    static let panel     = Color(hex: 0x161b22)
    static let panel2    = Color(hex: 0x1c2330)
    static let panel3    = Color(hex: 0x232c3b)
    static let line      = Color(hex: 0x2d3646)

    static let text      = Color(hex: 0xe6edf3)
    static let text2     = Color(hex: 0x9aa7b8)
    static let text3     = Color(hex: 0x6b7889)

    static let accent    = Color(hex: 0x4ea1ff)   // 主色：请求 / Prefill
    static let cyan      = Color(hex: 0x39c5cf)   // Decode / 求和
    static let amber     = Color(hex: 0xf0a44a)   // 部分归约 / 警告
    static let green     = Color(hex: 0x3fb950)   // 正常 / 成功
    static let red       = Color(hex: 0xf85149)   // 错误 / 逾时
    static let purple    = Color(hex: 0xc678dd)

    static let rS: CGFloat = 8
    static let rM: CGFloat = 14
    static let rL: CGFloat = 20
    static let gap: CGFloat = 14
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

// MARK: - 卡片

struct CardStyle: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(DS.panel)
            .clipShape(RoundedRectangle(cornerRadius: DS.rM, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .strokeBorder(DS.line, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardStyle(padding: padding))
    }
}

// MARK: - 按钮

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 通用小件

/// 一行「标签 + 值」，值右对齐。
struct MetricRow: View {
    let label: String
    let value: String
    var tint: Color = DS.text
    var mono: Bool = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(DS.text2)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 13, weight: .medium, design: mono ? .monospaced : .default))
                .foregroundStyle(tint)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct TagChip: View {
    let text: String
    var accent: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(accent ? DS.accent : DS.text2)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(accent ? DS.accent.opacity(0.12) : DS.panel2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(accent ? DS.accent.opacity(0.45) : DS.line, lineWidth: 1)
            )
    }
}

/// 分段控件。
struct SegmentedBar<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                let active = item.0 == selection
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { selection = item.0 }
                } label: {
                    Text(item.1)
                        .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? DS.text : DS.text2)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(active ? DS.panel3 : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DS.panel2)
        )
    }
}
