import SwiftUI
import UIKit

// MARK: - 色板

enum PV {
    static let bg      = Color(hex: 0x07080B)
    static let panel   = Color(hex: 0x0C0E13)
    static let s1      = Color(hex: 0x14171E)
    static let s2      = Color(hex: 0x1B1F28)
    static let s3      = Color(hex: 0x242A36)
    static let line    = Color.white.opacity(0.075)
    static let line2   = Color.white.opacity(0.16)
    static let fg      = Color(hex: 0xF3F5F8)
    static let fg2     = Color(hex: 0x98A2B3)
    static let fg3     = Color(hex: 0x5E6777)
    static let gold    = Color(hex: 0xE7C07E)
    static let goldDim = Color(hex: 0x1A1408)
    static let red     = Color(hex: 0xE4573D)
    static let redText = Color(hex: 0xFF8E76)
    static let green   = Color(hex: 0x57D6A3)
    static let blue    = Color(hex: 0x3478F6)

    static let goldSoft  = Color(hex: 0xE7C07E).opacity(0.13)
    static let redSoft   = Color(hex: 0xE4573D).opacity(0.14)
    static let greenSoft = Color(hex: 0x57D6A3).opacity(0.12)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

// MARK: - 按钮

struct PVButton: View {
    enum Style { case primary, ghost, soft, danger }

    let title: String
    var icon: String? = nil
    var style: Style = .primary
    var enabled: Bool = true
    var height: CGFloat = 50
    let action: () -> Void

    private var fill: Color {
        switch style {
        case .primary: return PV.gold
        case .ghost:   return PV.s2
        case .soft:    return PV.goldSoft
        case .danger:  return PV.redSoft
        }
    }

    private var foreground: Color {
        switch style {
        case .primary: return PV.goldDim
        case .ghost:   return PV.fg
        case .soft:    return PV.gold
        case .danger:  return PV.redText
        }
    }

    private var border: Color {
        switch style {
        case .primary: return .clear
        case .ghost:   return PV.line2
        case .soft:    return PV.gold.opacity(0.28)
        case .danger:  return PV.red.opacity(0.32)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                }
                Text(title).font(.system(size: 15.5, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .foregroundColor(foreground)
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.42)
    }
}

// MARK: - 卡片 / 行

struct PVCard<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PV.s1)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(PV.line, lineWidth: 1)
            )
    }
}

struct PVRow<Right: View>: View {
    let icon: String
    var tint: Color = PV.fg2
    var iconBg: Color = PV.s2
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var right: Right

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(iconBg)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(tint)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 14.5)).foregroundColor(PV.fg)
                if let subtitle {
                    Text(subtitle).font(.system(size: 11.5)).foregroundColor(PV.fg3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            right
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

extension PVRow where Right == EmptyView {
    init(icon: String, tint: Color = PV.fg2, iconBg: Color = PV.s2,
         title: String, subtitle: String? = nil) {
        self.init(icon: icon, tint: tint, iconBg: iconBg, title: title, subtitle: subtitle) {
            EmptyView()
        }
    }
}

struct PVChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(PV.fg3)
    }
}

struct PVDivider: View {
    var body: some View {
        Rectangle().fill(PV.line).frame(height: 0.7)
    }
}

// MARK: - 输入框

struct PVField: View {
    var icon: String = "key.fill"
    let placeholder: String
    @Binding var text: String
    var secure: Bool = false
    var error: Bool = false
    var ok: Bool = false
    var onSubmit: (() -> Void)? = nil

    @State private var reveal = false
    @FocusState private var focused: Bool

    private var strokeColor: Color {
        if error { return PV.red.opacity(0.6) }
        if ok { return PV.green.opacity(0.45) }
        return focused ? PV.gold.opacity(0.5) : PV.line2
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundColor(error ? PV.redText : PV.fg3)

            Group {
                if secure && !reveal {
                    SecureField("", text: $text, prompt: Text(placeholder).foregroundColor(PV.fg3))
                } else {
                    TextField("", text: $text, prompt: Text(placeholder).foregroundColor(PV.fg3))
                }
            }
            .font(.system(size: 16))
            .foregroundColor(PV.fg)
            .focused($focused)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            // 关键：密码框绝不能触发 iCloud 钥匙串保存建议，
            // 否则库密码会被同步上云，与整个产品目的相反。
            .textContentType(.oneTimeCode)
            .submitLabel(.go)
            .onSubmit { onSubmit?() }

            if secure {
                Button {
                    reveal.toggle()
                } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .font(.system(size: 15))
                        .foregroundColor(PV.fg3)
                }
                .buttonStyle(.plain)
            }

            if ok {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 17))
                    .foregroundColor(PV.green)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(error ? PV.red.opacity(0.07) : PV.s1)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(strokeColor, lineWidth: 1)
        )
    }
}

// MARK: - 提示块

struct PVCallout: View {
    enum Kind { case info, warn, good }
    let kind: Kind
    let text: String

    private var tint: Color {
        switch kind {
        case .info: return PV.gold
        case .warn: return PV.redText
        case .good: return PV.green
        }
    }

    private var bg: Color {
        switch kind {
        case .info: return PV.s1
        case .warn: return PV.redSoft
        case .good: return PV.greenSoft
        }
    }

    private var icon: String {
        switch kind {
        case .info: return "info.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .good: return "checkmark.seal.fill"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(tint)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundColor(kind == .warn ? Color(hex: 0xFFC2B3) : PV.fg2)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .background(bg)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(kind == .warn ? PV.red.opacity(0.26) : PV.line, lineWidth: 1)
        )
    }
}

// MARK: - 进度环

struct PVRing: View {
    var progress: Double
    var size: CGFloat = 132
    var lineWidth: CGFloat = 7

    var body: some View {
        ZStack {
            Circle()
                .stroke(PV.s2, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(PV.gold, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.25), value: progress)
            Text("\(Int(progress * 100))%")
                .font(.system(size: size * 0.2, weight: .bold, design: .rounded))
                .foregroundColor(PV.fg)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 页头

struct PVHeader: View {
    let title: String
    let subtitle: String?
    let actions: AnyView

    init(title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.actions = AnyView(EmptyView())
    }

    init<A: View>(title: String, subtitle: String? = nil, @ViewBuilder actions: () -> A) {
        self.title = title
        self.subtitle = subtitle
        self.actions = AnyView(actions())
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(PV.fg)
                    .tracking(-0.4)
                if let subtitle {
                    Text(subtitle).font(.system(size: 12.5)).foregroundColor(PV.fg3)
                }
            }
            Spacer()
            HStack(spacing: 8) { actions }.padding(.top, 2)
        }
        .padding(.horizontal, 20)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }
}

struct PVIconButton: View {
    let icon: String
    var primary: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(primary ? PV.goldDim : PV.fg2)
                .frame(width: 36, height: 36)
                .background(primary ? PV.gold : PV.s2)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(primary ? Color.clear : PV.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 分组标题

struct PVSectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(PV.fg3)
            .tracking(0.4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 16)
            .padding(.bottom, 7)
    }
}

// MARK: - 空状态

struct PVEmptyState: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(PV.s1)
                    .frame(width: 96, height: 96)
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(PV.line2, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .frame(width: 96, height: 96)
                Image(systemName: icon)
                    .font(.system(size: 34, weight: .light))
                    .foregroundColor(PV.fg3)
            }
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundColor(PV.fg)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundColor(PV.fg3)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            if let actionTitle, let action {
                PVButton(title: actionTitle, style: .soft, height: 42, action: action)
                    .frame(width: 160)
                    .padding(.top, 4)
            }
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 顶栏（二级页）

struct PVNavBar<Trailing: View>: View {
    let title: String
    var backTitle: String = "返回"
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                HStack(spacing: 2) {
                    Image(systemName: "chevron.left").font(.system(size: 15, weight: .semibold))
                    Text(backTitle).font(.system(size: 14))
                }
                .foregroundColor(PV.gold)
                .fixedSize()
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(PV.fg)
                .lineLimit(1)

            Spacer(minLength: 4)

            trailing
                .frame(minWidth: 56, alignment: .trailing)
        }
        .frame(height: 46)
        .padding(.horizontal, 16)
    }
}

extension PVNavBar where Trailing == EmptyView {
    init(title: String, backTitle: String = "返回", onBack: @escaping () -> Void) {
        self.init(title: title, backTitle: backTitle, onBack: onBack) { EmptyView() }
    }
}

// MARK: - 左滑返回

/// 隐藏系统导航栏后，`interactivePopGestureRecognizer` 会被系统一并禁用，
/// 二级页的「左滑返回」随之失效。这里把它的 delegate 换成一个
/// 「栈深 > 1 才放行」的实现：手势恢复，同时不会在根页面误触发（那会让界面卡死）。
final class PVPopGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    static let shared = PVPopGestureDelegate()
    weak var navigation: UINavigationController?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        (navigation?.viewControllers.count ?? 0) > 1
    }
}

/// 挂在页面上即可恢复左滑返回。每进入一个页面重新挂一次，
/// 是为了抵消 SwiftUI 每次 push 后对导航栏状态的刷新。
struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Helper { Helper() }
    func updateUIViewController(_ vc: Helper, context: Context) { vc.apply() }

    final class Helper: UIViewController {
        override func loadView() {
            let v = UIView()
            v.backgroundColor = .clear
            v.isUserInteractionEnabled = false
            view = v
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            apply()
        }

        func apply() {
            DispatchQueue.main.async { [weak self] in
                self?.install()
                // 转场结束后系统可能又按自己的规则把手势关掉，补一次
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    self?.install()
                }
            }
        }

        private func install() {
            guard let nav = findNavigation() else { return }
            guard let gesture = nav.interactivePopGestureRecognizer else { return }
            // 转场进行中不要动它，否则会在动画中途插进一次 pop
            guard nav.transitionCoordinator == nil else { return }
            PVPopGestureDelegate.shared.navigation = nav
            if gesture.delegate !== PVPopGestureDelegate.shared {
                gesture.delegate = PVPopGestureDelegate.shared
            }
            let shouldEnable = nav.viewControllers.count > 1
            if gesture.isEnabled != shouldEnable {
                gesture.isEnabled = shouldEnable
            }
        }

        private func findNavigation() -> UINavigationController? {
            if let nav = navigationController { return nav }
            var current: UIViewController? = self
            while let vc = current {
                if let nav = vc as? UINavigationController { return nav }
                current = vc.parent
            }
            return nil
        }
    }
}

extension View {
    func pvSwipeBack() -> some View {
        overlay(alignment: .topLeading) {
            SwipeBackEnabler()
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
    }
}
