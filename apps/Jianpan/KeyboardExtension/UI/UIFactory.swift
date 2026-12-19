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
            (r, g, b) = (91, 92, 240)
        }
        return UIColor(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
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
        color: UIColor = .systemIndigo,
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

    /// 统一卡片：圆角 16 + 1px 描边，不嵌套卡片
    static func card(
        _ views: [UIView],
        spacing: CGFloat = 6,
        insets: UIEdgeInsets = UIEdgeInsets(top: 9, left: 10, bottom: 9, right: 10),
        background: UIColor = .secondarySystemGroupedBackground
    ) -> UIView {
        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = background
        card.layer.cornerRadius = 16
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.separator.cgColor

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
        let stack = hstack([left, spacer, right], spacing: spacing)
        return stack
    }

    static func spinner() -> UIActivityIndicatorView {
        let view = UIActivityIndicatorView(style: .medium)
        view.startAnimating()
        view.setContentHuggingPriority(.required, for: .horizontal)
        return view
    }
}
