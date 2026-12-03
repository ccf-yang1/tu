import SwiftUI

// MARK: - 令牌

enum PV {
    static let bg = Color(hex: 0xFAF6F0)
    static let card = Color.white
    static let card2 = Color(hex: 0xF5EEE5)
    static let card3 = Color(hex: 0xFBF3EA)
    static let text = Color(hex: 0x2B211B)
    static let text2 = Color(hex: 0x6F6157)
    static let text3 = Color(hex: 0xA6978B)
    static let line = Color(hex: 0xEDE3D7)
    static let line2 = Color(hex: 0xE3D5C5)
    static let accent = Color(hex: 0xD9663D)
    static let accentSoft = Color(hex: 0xFBEADF)
    static let ok = Color(hex: 0x4F8F6B)
    static let okSoft = Color(hex: 0xE9F2EC)
    static let danger = Color(hex: 0xBF4F3C)
    static let dangerSoft = Color(hex: 0xFBEAE6)
    static let warn = Color(hex: 0xA9761F)
    static let warnSoft = Color(hex: 0xFBF0D6)

    static func tint(_ side: Side) -> Color { Color(hex: side.accentHex) }

    static func soft(_ side: Side) -> Color {
        side == .mom ? Color(hex: 0xFBEADF) : Color(hex: 0xE9F2EC)
    }
}

extension Color {
    init(hex: Int) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: 1)
    }
}

// MARK: - 容器

struct PVCard<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = 18
    var fill: Color = PV.card
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(PV.line, lineWidth: 0.8)
            )
    }
}

struct PVSectionTitle: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(PV.text3)
                .textCase(.uppercase)
                .tracking(0.4)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11.5))
                    .foregroundColor(PV.text3)
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - 控件

struct PVChip: View {
    let title: String
    var icon: String? = nil
    let selected: Bool
    var tint: Color = PV.accent
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
            }
            .foregroundColor(selected ? .white : PV.text2)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(
                Capsule().fill(selected ? tint : PV.card)
            )
            .overlay(
                Capsule().stroke(selected ? Color.clear : PV.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct PVButton: View {
    enum Style {
        case primary
        case ghost
        case danger
        case subtle
    }

    let title: String
    var style: Style = .primary
    var tint: Color = PV.accent
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15.5, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: style == .subtle ? 42 : 48)
                .foregroundColor(foreground)
                .background(background)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(borderColor, lineWidth: style == .ghost ? 1 : 0)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.4)
        .disabled(!enabled)
    }

    private var foreground: Color {
        switch style {
        case .primary: return .white
        case .ghost: return PV.text
        case .danger: return PV.danger
        case .subtle: return tint
        }
    }

    private var background: Color {
        switch style {
        case .primary: return tint
        case .ghost: return PV.card
        case .danger: return PV.dangerSoft
        case .subtle: return .clear
        }
    }

    private var borderColor: Color {
        style == .ghost ? PV.line2 : Color.clear
    }
}

struct ProgressRing: View {
    var progress: Double
    var size: CGFloat = 60
    var lineWidth: CGFloat = 6
    var tint: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.14), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.002, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

struct PVBadge: View {
    let text: String
    var color: Color = PV.text2
    var background: Color = PV.card2

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(background))
    }
}

// MARK: - 空态

struct PVEmpty: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(PV.card2).frame(width: 64, height: 64)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(PV.text3)
            }
            .padding(.bottom, 2)

            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(PV.text)

            Text(message)
                .font(.system(size: 12.5))
                .foregroundColor(PV.text3)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .padding(.horizontal, 30)

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(PV.accent)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Capsule().fill(PV.accentSoft))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
    }
}

// MARK: - 弹层外壳

struct PVSheetHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailingTitle: String? = nil
    var trailingEnabled: Bool = true
    var onClose: () -> Void
    var onTrailing: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center) {
            Button(action: onClose) {
                Text("取消")
                    .font(.system(size: 15))
                    .foregroundColor(PV.text2)
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(PV.text)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(PV.text3)
                }
            }

            Spacer()

            if let trailingTitle, let onTrailing {
                Button(action: onTrailing) {
                    Text(trailingTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(trailingEnabled ? PV.accent : PV.text3)
                }
                .buttonStyle(.plain)
                .disabled(!trailingEnabled)
            } else {
                Text("取消").font(.system(size: 15)).opacity(0)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

// MARK: - 弹提示

struct PVToastModifier: ViewModifier {
    @Binding var text: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text {
                Text(text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.82)))
                    .padding(.bottom, 74)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                            withAnimation { self.text = nil }
                        }
                    }
                    .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    func pvToast(_ text: Binding<String?>) -> some View {
        modifier(PVToastModifier(text: text))
    }
}
