import UIKit

enum UIFactory {
    static func color(hex: String) -> UIColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r: UInt64
        let g: UInt64
        let b: UInt64
        if cleaned.count == 6 {
            (r, g, b) = ((value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF)
        } else {
            (r, g, b) = (76, 110, 245)
        }
        return UIColor(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
    }

    static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor(dynamicProvider: { trait in
            trait.userInterfaceStyle == .dark ? dark : light
        })
    }

    static func label(
        _ text: String,
        size: CGFloat,
        weight: UIFont.Weight = .regular,
        color: UIColor = .label,
        lines: Int = 0
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = lines
        return label
    }

    static func button(
        _ title: String,
        filled: Bool,
        color: UIColor = Theme.accent,
        fontSize: CGFloat = 12,
        capsule: Bool = false,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
    ) -> UIButton {
        var cfg = filled ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        cfg.title = title
        cfg.cornerStyle = capsule ? .capsule : .medium
        cfg.baseBackgroundColor = color
        cfg.baseForegroundColor = filled ? .white : color
        cfg.contentInsets = insets
        cfg.titleLineBreakMode = .byTruncatingTail
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
            return out
        }
        let button = UIButton(configuration: cfg)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    /// 顶栏胶囊按钮：白底 + 细描边 + 轻阴影（参考淡紫浅色键盘的悬浮感）
    static func pill(
        _ title: String,
        foreground: UIColor = .label,
        background: UIColor = Theme.panel,
        fontSize: CGFloat = 11,
        weight: UIFont.Weight = .semibold,
        insets: NSDirectionalEdgeInsets = NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
    ) -> UIButton {
        var cfg = UIButton.Configuration.filled()
        cfg.title = title
        cfg.cornerStyle = .capsule
        cfg.baseBackgroundColor = background
        cfg.baseForegroundColor = foreground
        cfg.contentInsets = insets
        cfg.titleLineBreakMode = .byTruncatingTail
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: fontSize, weight: weight)
            return out
        }
        let button = UIButton(configuration: cfg)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.titleLabel?.numberOfLines = 1
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.08
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 2.5
        return button
    }

    /// 统一卡片：圆角 16 + 1px 描边，不嵌套卡片
    static func card(
        _ views: [UIView],
        spacing: CGFloat = 6,
        insets: UIEdgeInsets = UIEdgeInsets(top: 9, left: 10, bottom: 9, right: 10),
        background: UIColor = Theme.panel
    ) -> UIView {
        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = background
        card.layer.cornerRadius = 16
        card.layer.borderWidth = 1
        card.layer.borderColor = Theme.panelBorder.cgColor

        let stack = vstack(views, spacing: spacing)
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: insets.top),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -insets.bottom),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: insets.left),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -insets.right)
        ])
        return card
    }

    static func vstack(_ views: [UIView], spacing: CGFloat = 6) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = spacing
        stack.alignment = .fill
        return stack
    }

    static func hstack(_ views: [UIView], spacing: CGFloat = 6, alignment: UIStackView.Alignment = .center) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = spacing
        stack.alignment = alignment
        return stack
    }

    /// 左右撑开的行：left + 弹簧 + right
    static func justify(_ left: UIView, _ right: UIView, spacing: CGFloat = 6) -> UIStackView {
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return hstack([left, spacer, right], spacing: spacing)
    }

    static func spinner() -> UIActivityIndicatorView {
        let view = UIActivityIndicatorView(style: .medium)
        view.startAnimating()
        view.setContentHuggingPriority(.required, for: .horizontal)
        return view
    }
}

/// 键盘整体视觉（参考逆向 IPA 的淡紫渐变 + 白色圆角按键 + 蓝色发送键）
enum Theme {
    static let accent = UIFactory.dynamic(
        light: UIFactory.color(hex: "4C6EF5"),
        dark: UIFactory.color(hex: "6EA8FE")
    )
    static let accentSoft = UIFactory.dynamic(
        light: UIFactory.color(hex: "E8ECFF"),
        dark: UIFactory.color(hex: "2A3350")
    )
    static let panel = UIFactory.dynamic(
        light: UIFactory.color(hex: "FFFFFF"),
        dark: UIFactory.color(hex: "232834")
    )
    static let panelBorder = UIFactory.dynamic(
        light: UIFactory.color(hex: "E3E5EC"),
        dark: UIFactory.color(hex: "323A4A")
    )
    static let keyboardTop = UIFactory.dynamic(
        light: UIFactory.color(hex: "F7F8FF"),
        dark: UIFactory.color(hex: "16171D")
    )
    static let keyboardBottom = UIFactory.dynamic(
        light: UIFactory.color(hex: "E7EBFF"),
        dark: UIFactory.color(hex: "1F2333")
    )
    static let keyLetter = UIFactory.dynamic(
        light: UIFactory.color(hex: "FFFFFF"),
        dark: UIFactory.color(hex: "2B2E3B")
    )
    static let keyLetterText = UIFactory.dynamic(
        light: UIFactory.color(hex: "11131F"),
        dark: UIFactory.color(hex: "F3F5FF")
    )
    static let keyFunction = UIFactory.dynamic(
        light: UIFactory.color(hex: "D6DAE7"),
        dark: UIFactory.color(hex: "343948")
    )
    static let keyFunctionText = UIFactory.dynamic(
        light: UIFactory.color(hex: "1B1E2E"),
        dark: UIFactory.color(hex: "E9EDFA")
    )
    static let keySend = UIFactory.dynamic(
        light: UIFactory.color(hex: "3F7BFF"),
        dark: UIFactory.color(hex: "4C86FF")
    )
    static let mutedText = UIFactory.dynamic(
        light: UIFactory.color(hex: "6B7191"),
        dark: UIFactory.color(hex: "9BA3C2")
    )
}

/// 键盘背景：从淡紫白到淡紫蓝的柔和渐变（深色走暗色渐变）
final class GradientBackgroundView: UIView {
    private let gradient = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        gradient.locations = [0, 1]
        layer.addSublayer(gradient)
        applyColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        applyColors()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        applyColors()
    }

    private func applyColors() {
        gradient.colors = [Theme.keyboardTop.cgColor, Theme.keyboardBottom.cgColor]
    }
}
