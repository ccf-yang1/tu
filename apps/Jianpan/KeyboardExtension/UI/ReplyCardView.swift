import UIKit

/// 回复卡：整张卡就是一个按钮（点一下插入），长按更多，左滑换一批。
final class ReplyCardView: UIView {
    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?
    var onSwipeLeft: (() -> Void)?

    private let textLabel = UILabel()

    init(text: String, index: Int, isStreaming: Bool, compact: Bool = false) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = Theme.panel
        layer.cornerRadius = 16
        layer.borderWidth = 1
        layer.borderColor = Theme.panelBorder.cgColor
        isUserInteractionEnabled = true
        accessibilityTraits = .button

        let badge = UILabel()
        badge.text = "\(index + 1)"
        badge.font = .systemFont(ofSize: 11, weight: .bold)
        badge.textColor = Theme.accent
        badge.textAlignment = .center
        badge.backgroundColor = Theme.accentSoft
        badge.layer.cornerRadius = 9
        badge.layer.masksToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 18),
            badge.heightAnchor.constraint(equalToConstant: 18)
        ])
        badge.setContentHuggingPriority(.required, for: .horizontal)
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)

        textLabel.text = isStreaming ? text + " ▍" : text
        textLabel.font = .systemFont(ofSize: compact ? 14 : 15, weight: .regular)
        textLabel.textColor = Theme.keyLetterText
        textLabel.numberOfLines = 0
        textLabel.lineBreakMode = .byWordWrapping
        textLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        textLabel.setContentHuggingPriority(.required, for: .vertical)

        let row = UIFactory.hstack([badge, textLabel], spacing: 8, alignment: .top)
        addSubview(row)

        let pad: CGFloat = compact ? 8 : 10
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: topAnchor, constant: pad),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.35
        addGestureRecognizer(longPress)

        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipeLeft))
        swipe.direction = .left
        addGestureRecognizer(swipe)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleTap() {
        onTap?()
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onLongPress?()
    }

    @objc private func handleSwipeLeft() {
        onSwipeLeft?()
    }
}
