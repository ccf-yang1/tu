import SwiftUI

enum DS {
    static let bg = Color(hex: 0x0A0C10)
    static let panel = Color(hex: 0x121722)
    static let panel2 = Color(hex: 0x1A212E)
    static let line = Color(hex: 0x252D3D)
    static let text = Color(hex: 0xEEF2F8)
    static let text2 = Color(hex: 0xA3AEC0)
    static let text3 = Color(hex: 0x6B7789)
    static let accent = Color(hex: 0x3FB950)
    static let accentInk = Color(hex: 0x04140A)
    static let danger = Color(hex: 0xF85149)
    static let dangerDeep = Color(hex: 0xC9382F)
    static let link = Color(hex: 0x58A6FF)
    static let warn = Color(hex: 0xD29922)
    static let tabbar = Color(hex: 0x101319)

    static let rS: CGFloat = 8
    static let rM: CGFloat = 14
    static let rL: CGFloat = 22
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

// MARK: - 按钮

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(isEnabled ? DS.accentInk : Color(hex: 0x5F7F68))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .fill(isEnabled ? DS.accent : Color(hex: 0x1D2A22))
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .stroke(isEnabled ? Color.clear : Color(hex: 0x26382C), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.86 : 1)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(DS.text)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .fill(DS.panel2)
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                            .stroke(DS.line, lineWidth: 1)
                    )
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct DangerOutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundColor(DS.danger)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .fill(Color(hex: 0x2A1413))
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .stroke(Color(hex: 0x4A2422), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

// MARK: - 容器

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                    .fill(DS.panel)
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                            .stroke(DS.line, lineWidth: 1)
                    )
            )
    }
}

/// 一组行，整体一个圆角背景，行间用 Hairline 分隔。
struct GroupCard<Content: View>: View {
    @ViewBuilder var content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                .fill(DS.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: DS.rM, style: .continuous)
                        .stroke(DS.line, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: DS.rM, style: .continuous))
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(DS.line).frame(height: 0.5)
    }
}

struct KVRow<Trailing: View>: View {
    var icon: String?
    var title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    init(icon: String? = nil,
         title: String,
         subtitle: String? = nil,
         @ViewBuilder trailing: () -> Trailing) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundColor(DS.text2)
                    .frame(width: 20)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14)).foregroundColor(DS.text)
                if let subtitle {
                    Text(subtitle).font(.system(size: 12)).foregroundColor(DS.text3)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
    }
}

struct SectionHeader: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.system(size: 11.5))
            .foregroundColor(DS.text3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.bottom, -4)
    }
}

struct Pill: View {
    var text: String
    var tint: Color = DS.text2
    var background: Color = Color.white.opacity(0.05)
    var border: Color = DS.line

    var body: some View {
        Text(text)
            .font(.system(size: 10.5))
            .foregroundColor(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(background))
            .overlay(Capsule().stroke(border, lineWidth: 1))
    }
}

struct Banner: View {
    enum Kind { case info, warn, error }

    var kind: Kind
    var icon: String
    var title: String?
    var message: String

    private var tint: Color {
        switch kind {
        case .info: return DS.link
        case .warn: return DS.warn
        case .error: return DS.danger
        }
    }

    private var bg: Color {
        switch kind {
        case .info: return Color(hex: 0x101C2C)
        case .warn: return Color(hex: 0x241D09)
        case .error: return Color(hex: 0x2A1413)
        }
    }

    private var border: Color {
        switch kind {
        case .info: return Color(hex: 0x22384F)
        case .warn: return Color(hex: 0x4A3C14)
        case .error: return Color(hex: 0x4A2422)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(tint)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(DS.text)
                }
                Text(message)
                    .font(.system(size: 12))
                    .foregroundColor(tint.opacity(0.95))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(bg))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(border, lineWidth: 1))
    }
}

struct EmptyState: View {
    var icon: String
    var title: String
    var message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 30, weight: .light))
                .foregroundColor(DS.text3)
                .frame(width: 74, height: 74)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(DS.panel2))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(DS.line, lineWidth: 1))
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(DS.text)
                .padding(.top, 2)
            Text(message)
                .font(.system(size: 13))
                .foregroundColor(DS.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 200)
                    .padding(.top, 6)
            }
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

struct ScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(DS.bg.ignoresSafeArea())
            .toolbarBackground(DS.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

extension View {
    func screenBackground() -> some View { modifier(ScreenBackground()) }

    func navTitle(_ text: String) -> some View {
        navigationTitle(text).navigationBarTitleDisplayMode(.inline)
    }
}

struct MonoText: View {
    var text: String
    var size: CGFloat = 13
    var color: Color = DS.text2

    var body: some View {
        Text(text)
            .font(.system(size: size, design: .monospaced))
            .foregroundColor(color)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}
