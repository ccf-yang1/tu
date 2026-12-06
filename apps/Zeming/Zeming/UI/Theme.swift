import SwiftUI

// MARK: - 设计令牌

enum DS {
    static let bg = Color(hex: 0xFAF6EE)
    static let bg2 = Color(hex: 0xF3EBDC)
    static let card = Color.white
    static let card2 = Color(hex: 0xFCF9F3)
    static let ink = Color(hex: 0x2B211B)
    static let ink2 = Color(hex: 0x6B5B4B)
    static let ink3 = Color(hex: 0xA3907A)
    static let line = Color(hex: 0xEDE3D3)
    static let line2 = Color(hex: 0xE2D5C0)
    static let accent = Color(hex: 0xA8402B)
    static let accent2 = Color(hex: 0xC25B41)
    static let accentSoft = Color(hex: 0xF7E7E0)
    static let danger = Color(hex: 0xB23B2E)
    static let dangerSoft = Color(hex: 0xFAE7E3)
    static let gold = Color(hex: 0xA87A38)

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func elementColor(_ e: String) -> Color {
        switch e {
        case "金": return Color(hex: 0x8E7130)
        case "木": return Color(hex: 0x4C7A56)
        case "水": return Color(hex: 0x3B6B85)
        case "火": return Color(hex: 0xB25A2E)
        default: return Color(hex: 0xA87A38)
        }
    }

    static func elementSoft(_ e: String) -> Color {
        switch e {
        case "金": return Color(hex: 0xF4EFDC)
        case "木": return Color(hex: 0xEDF3EE)
        case "水": return Color(hex: 0xE8F0F5)
        case "火": return Color(hex: 0xFBEBE0)
        default: return Color(hex: 0xF7F0E0)
        }
    }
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

// MARK: - 通用修饰

struct CardStyle: ViewModifier {
    var padding: CGFloat = 14
    var radius: CGFloat = 17
    var fill: Color = DS.card

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(DS.line, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 14, radius: CGFloat = 17, fill: Color = DS.card) -> some View {
        modifier(CardStyle(padding: padding, radius: radius, fill: fill))
    }
}

// MARK: - 小部件

struct SectionLabel: View {
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(DS.ink)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11))
                    .foregroundStyle(DS.ink3)
            }
            Spacer(minLength: 0)
            if let action {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text("全部")
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                    }
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.accent)
                }
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }
}

struct ElementTag: View {
    let text: String
    let element: String
    var solid: Bool = false
    var height: CGFloat = 18

    var body: some View {
        Text(text)
            .font(.system(size: height < 20 ? 10 : 10.5, weight: .semibold))
            .foregroundStyle(solid ? .white : DS.elementColor(element))
            .padding(.horizontal, 7)
            .frame(height: height)
            .background(
                Capsule().fill(solid ? DS.elementColor(element) : DS.elementSoft(element))
            )
    }
}

struct SoftTag: View {
    let text: String
    var color: Color = DS.ink2
    var bg: Color = Color(hex: 0xF3EEE4)

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(Capsule().fill(bg))
    }
}

/// 主按钮
struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)) }
                Text(title).font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DS.accent)
            )
        }
        .buttonStyle(.plain)
    }
}

/// 次按钮（描边）
struct GhostButton: View {
    let title: String
    var icon: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)) }
                Text(title).font(.system(size: 14.5, weight: .medium))
            }
            .foregroundStyle(DS.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(DS.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(DS.line2, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// 名字列表行
private func subtitle(_ entry: NameEntry) -> String {
    if entry.short.isEmpty { return entry.mean }
    if entry.mean.contains(String(entry.short.prefix(2))) { return entry.mean }
    return entry.mean + " · " + entry.short
}

struct NameRow: View {
    let entry: NameEntry
    var surname: String = "杨"
    var showSex: Bool = false
    var favorite: Bool = false
    var onFav: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.full(surname))
                        .font(DS.serif(21, .semibold))
                        .foregroundStyle(DS.ink)
                    Text(entry.py)
                        .font(.system(size: 10.5))
                        .foregroundStyle(DS.ink3)
                    ElementTag(text: entry.elementLabel, element: entry.main)
                    if showSex {
                        SoftTag(
                            text: entry.sex,
                            color: entry.sex == "男" ? Color(hex: 0x8A7C6E) : Color(hex: 0xA8654F),
                            bg: entry.sex == "男" ? Color(hex: 0xF3EEE4) : Color(hex: 0xF5E8E3)
                        )
                    }
                }
                Text(subtitle(entry))
                    .font(.system(size: 11.5))
                    .foregroundStyle(DS.ink2)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button(action: onFav) {
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(favorite ? DS.accent : DS.ink3)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous).fill(DS.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(DS.line, lineWidth: 1)
        )
        .contentShape(Rectangle())
    }
}

/// 空态
struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(DS.card)
                    .frame(width: 92, height: 92)
                Image(systemName: icon)
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(DS.accent)
            }
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(DS.ink)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(DS.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 24)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DS.ink)
                        .padding(.horizontal, 18)
                        .frame(height: 38)
                        .background(Capsule().fill(DS.card))
                        .overlay(Capsule().stroke(DS.line2, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
    }
}

/// 页面底色 + 内容
struct PageBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(DS.bg.ignoresSafeArea())
    }
}

extension View {
    func pageBackground() -> some View { modifier(PageBackground()) }
}
