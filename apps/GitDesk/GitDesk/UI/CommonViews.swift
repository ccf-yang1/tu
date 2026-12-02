import SwiftUI

struct AvatarView: View {
    var login: String
    var size: CGFloat = 30

    private var initials: String {
        let letters = login.prefix(2).uppercased()
        return String(letters)
    }

    private var colors: [Color] {
        let palettes: [[UInt32]] = [
            [0x7EE0A8, 0x4AA8FF],
            [0xFFD08A, 0xFF9F6B],
            [0xC9B6FF, 0x8A7BFF],
            [0x8FD8FF, 0x5B8CFF],
            [0xFFB3C1, 0xE06B8B],
            [0xB8F0C4, 0x3FB950],
        ]
        let index = abs(login.hashValue) % palettes.count
        return palettes[index].map { Color(hex: $0) }
    }

    var body: some View {
        Circle()
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(
                Text(initials)
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundColor(Color(hex: 0x06121C))
            )
    }
}

struct SearchField: View {
    @Binding var text: String
    var placeholder: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(DS.text3)
            TextField(placeholder, text: $text)
                .font(.system(size: 14))
                .foregroundColor(DS.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(DS.text3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(DS.panel))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(DS.line, lineWidth: 1))
    }
}

struct FilterChip: View {
    var title: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundColor(selected ? Color(hex: 0x7EE08A) : DS.text2)
                .padding(.horizontal, 12)
                .frame(height: 29)
                .background(Capsule().fill(selected ? Color(hex: 0x12291A) : DS.panel))
                .overlay(Capsule().stroke(selected ? Color(hex: 0x2A5C34) : DS.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct SkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat
    var radius: CGFloat = 6

    @State private var phase: CGFloat = -1

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color(hex: 0x1A2130))
            .frame(width: width, height: height)
            .overlay(
                GeometryReader { geo in
                    LinearGradient(colors: [.clear, Color.white.opacity(0.045), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: geo.size.width * 0.6)
                        .offset(x: phase * geo.size.width * 1.6)
                }
                .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            )
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
            .clipped()
    }
}

struct SkeletonRepoRow: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SkeletonBlock(width: 38, height: 38, radius: 11)
            VStack(alignment: .leading, spacing: 9) {
                SkeletonBlock(width: 120, height: 12)
                SkeletonBlock(width: 210, height: 10)
                SkeletonBlock(width: 80, height: 10)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).fill(DS.panel))
        .overlay(RoundedRectangle(cornerRadius: DS.rM, style: .continuous).stroke(DS.line, lineWidth: 1))
    }
}

/// 一行「标题 — 值 — 箭头」
struct ValueRow: View {
    var title: String
    var value: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 14)).foregroundColor(DS.text)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 13)).foregroundColor(DS.text3)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(DS.text3)
            }
        }
        .padding(.horizontal, 15)
        .frame(height: 50)
        .contentShape(Rectangle())
    }
}

struct ToggleRow: View {
    var icon: String?
    var title: String
    var subtitle: String?
    @Binding var isOn: Bool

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
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(DS.accent)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
    }
}
