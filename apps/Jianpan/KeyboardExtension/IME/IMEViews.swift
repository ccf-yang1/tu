import UIKit

enum IMEKeyEvent {
    case digit(String)
    case letter(String)
    case text(String)
    case backspace
    case space
    case enter
    case punctuation
    case punctuationLong
    case toggleLanguage
    case symbols
    case backToLetters
    case globeTap
    case globeLong(UIEvent?)
    case candidate(Int)
    case candidateLong(Int)
    case nextPage
    case raw
}

/// 记录最后一次触摸的 UIEvent，供地球键长按调出系统输入法列表
final class GlobeButton: UIButton {
    private(set) var lastEvent: UIEvent?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        lastEvent = event
        super.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let event { lastEvent = event }
        super.touchesMoved(touches, with: event)
    }
}

/// 候选条：组合串 + 26 键原串格 + 候选词（点选 / 长按降权）+ 翻页按钮
final class CandidateBarView: UIView {
    var onEvent: ((IMEKeyEvent) -> Void)?

    private let compositionLabel = UILabel()
    private let rawButton = UIButton(type: .system)
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let pageButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false

        compositionLabel.font = .systemFont(ofSize: 11, weight: .medium)
        compositionLabel.textColor = .secondaryLabel
        compositionLabel.lineBreakMode = .byTruncatingHead
        compositionLabel.setContentHuggingPriority(.required, for: .horizontal)
        compositionLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 66).isActive = true

        rawButton.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        rawButton.setTitleColor(.secondaryLabel, for: .normal)
        rawButton.setContentHuggingPriority(.required, for: .horizontal)
        rawButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        rawButton.addAction(UIAction { [weak self] _ in
            self?.onEvent?(.raw)
        }, for: .touchUpInside)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = false
        scroll.setContentHuggingPriority(.defaultLow, for: .horizontal)
        scroll.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 1
        stack.alignment = .center
        scroll.addSubview(stack)

        pageButton.titleLabel?.font = .systemFont(ofSize: 11, weight: .semibold)
        pageButton.setTitleColor(.secondaryLabel, for: .normal)
        pageButton.setContentHuggingPriority(.required, for: .horizontal)
        pageButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        pageButton.addAction(UIAction { [weak self] _ in
            self?.onEvent?(.nextPage)
        }, for: .touchUpInside)

        let root = UIStackView(arrangedSubviews: [compositionLabel, rawButton, scroll, pageButton])
        root.translatesAutoresizingMaskIntoConstraints = false
        root.axis = .horizontal
        root.spacing = 4
        root.alignment = .center
        addSubview(root)

        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            root.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            root.topAnchor.constraint(equalTo: topAnchor),
            root.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(composing: String, raw: String?, candidates: [Candidate], page: Int, pageCount: Int) {
        compositionLabel.text = composing
        compositionLabel.isHidden = composing.isEmpty

        rawButton.setTitle(raw, for: .normal)
        rawButton.isHidden = (raw ?? "").isEmpty

        pageButton.setTitle(pageCount > 1 ? "\(page + 1)/\(pageCount)" : "", for: .normal)
        pageButton.isHidden = pageCount <= 1

        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if candidates.isEmpty {
            let label = UILabel()
            label.text = composing.isEmpty ? "" : "…"
            label.font = .systemFont(ofSize: 14)
            label.textColor = .tertiaryLabel
            stack.addArrangedSubview(label)
            return
        }
        for (index, candidate) in candidates.enumerated() {
            var cfg = UIButton.Configuration.plain()
            cfg.title = candidate.text
            cfg.baseForegroundColor = .label
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 7, bottom: 2, trailing: 7)
            cfg.titleLineBreakMode = .byTruncatingTail
            let weight: UIFont.Weight = index == 0 ? .semibold : .regular
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: 16, weight: weight)
                return out
            }
            let button = UIButton(configuration: cfg)
            button.tag = index
            button.addAction(UIAction { [weak self] _ in
                self?.onEvent?(.candidate(index))
            }, for: .touchUpInside)
            let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleCandidateLongPress(_:)))
            longPress.minimumPressDuration = 0.38
            button.addGestureRecognizer(longPress)
            stack.addArrangedSubview(button)
        }
    }

    @objc private func handleCandidateLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let tag = gesture.view?.tag else { return }
        onEvent?(.candidateLong(tag))
    }
}

typealias KeyItem = (view: UIView, weight: CGFloat)

/// 手动 frame 布局的按键面板：每行按权重分宽度，行高均分（避免嵌套 stack 的布局开销与约束冲突）
final class KeyPanelView: UIView {
    private var rows: [[KeyItem]] = []
    private var rowCount = 0

    override func layoutSubviews() {
        super.layoutSubviews()
        guard rowCount > 0, bounds.width > 0, bounds.height > 0 else { return }
        let spacing: CGFloat = 5
        let rowHeight = (bounds.height - spacing * CGFloat(rowCount - 1)) / CGFloat(rowCount)
        for (rowIndex, row) in rows.enumerated() {
            let y = CGFloat(rowIndex) * (rowHeight + spacing)
            let totalWeight = row.reduce(CGFloat(0)) { $0 + $1.weight }
            let available = bounds.width - spacing * CGFloat(max(0, row.count - 1))
            var x: CGFloat = 0
            for item in row {
                let width = totalWeight > 0 ? available * item.weight / totalWeight : 0
                item.view.frame = CGRect(x: x, y: y, width: max(0, width), height: rowHeight)
                x += width + spacing
            }
        }
    }

    func setRows(_ newRows: [[(view: UIView, weight: CGFloat)]]) {
        subviews.forEach { $0.removeFromSuperview() }
        rows = newRows
        rowCount = newRows.count
        for row in newRows {
            for item in row { addSubview(item.view) }
        }
        setNeedsLayout()
    }
}

/// 键盘主面板：候选条（32pt）+ 九宫格 / 26 键 / 数字符号页
final class IMEKeyboardView: UIView {
    var onEvent: ((IMEKeyEvent) -> Void)?

    private let candidateBar = CandidateBarView()
    private let keyPanel = KeyPanelView()
    private var candidateHeightConstraint: NSLayoutConstraint!
    private var keyTopConstraint: NSLayoutConstraint!

    private var layoutMode: IMEInputMode?
    private var globeVisible = true
    private var globeButton = GlobeButton(type: .system)

    private var backspaceTimer: Timer?
    private var backspaceActive = false
    private var backspaceDidRepeat = false

    var globeSourceView: UIView { globeButton }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        candidateBar.translatesAutoresizingMaskIntoConstraints = false
        keyPanel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(candidateBar)
        addSubview(keyPanel)

        candidateBar.onEvent = { [weak self] event in self?.onEvent?(event) }

        candidateHeightConstraint = candidateBar.heightAnchor.constraint(equalToConstant: 32)
        keyTopConstraint = keyPanel.topAnchor.constraint(equalTo: candidateBar.bottomAnchor, constant: 3)
        NSLayoutConstraint.activate([
            candidateBar.topAnchor.constraint(equalTo: topAnchor),
            candidateBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            candidateBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            candidateHeightConstraint,
            keyTopConstraint,
            keyPanel.leadingAnchor.constraint(equalTo: leadingAnchor),
            keyPanel.trailingAnchor.constraint(equalTo: trailingAnchor),
            keyPanel.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Render

    func render(state: IMEState, showGlobe: Bool) {
        if layoutMode != state.mode || globeVisible != showGlobe {
            layoutMode = state.mode
            globeVisible = showGlobe
            rebuildKeys(state: state, showGlobe: showGlobe)
        }
        let showBar = state.isChinese
        candidateBar.isHidden = !showBar
        candidateHeightConstraint.constant = showBar ? 32 : 0
        keyTopConstraint.constant = showBar ? 3 : 0
        candidateBar.update(
            composing: state.compositionDisplay,
            raw: state.showsRawCell ? state.composing : nil,
            candidates: state.pageCandidates,
            page: state.page,
            pageCount: state.pageCount
        )
    }

    // MARK: - Key factory

    private enum KeyStyle {
        case letter
        case function
        case space
        case enter
    }

    private func styleColors(_ style: KeyStyle) -> (bg: UIColor, fg: UIColor) {
        switch style {
        case .letter:
            return (UIColor.secondarySystemFill, .label)
        case .function:
            return (UIColor.tertiarySystemFill, .label)
        case .space:
            return (UIColor.systemGray5, .label)
        case .enter:
            return (UIColor.systemIndigo, .white)
        }
    }

    private func applyStyle(_ button: UIButton, title: String, sub: String?, style: KeyStyle, titleSize: CGFloat? = nil) {
        let colors = styleColors(style)
        var cfg = UIButton.Configuration.filled()
        cfg.baseBackgroundColor = colors.bg
        cfg.baseForegroundColor = colors.fg
        cfg.cornerStyle = .fixed
        cfg.background.cornerRadius = 7
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)
        cfg.titleLineBreakMode = .byWordWrapping
        cfg.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in colors.bg }

        let primarySize: CGFloat = titleSize ?? (sub == nil ? 15 : 18)
        let attr = NSMutableAttributedString()
        attr.append(NSAttributedString(string: title, attributes: [
            .font: UIFont.systemFont(ofSize: primarySize, weight: .medium),
            .foregroundColor: colors.fg
        ]))
        if let sub, !sub.isEmpty {
            attr.append(NSAttributedString(string: "\n" + sub, attributes: [
                .font: UIFont.systemFont(ofSize: 9, weight: .medium),
                .foregroundColor: colors.fg.withAlphaComponent(0.72)
            ]))
        }
        cfg.attributedTitle = AttributedString(attr)
        button.configuration = cfg
        button.titleLabel?.numberOfLines = 2
        button.titleLabel?.textAlignment = .center
        button.translatesAutoresizingMaskIntoConstraints = true
    }

    private func makeButton(_ title: String, sub: String? = nil, style: KeyStyle, titleSize: CGFloat? = nil) -> UIButton {
        let button = UIButton(type: .system)
        applyStyle(button, title: title, sub: sub, style: style, titleSize: titleSize)
        return button
    }

    private func wire(_ button: UIButton, _ event: IMEKeyEvent) {
        button.addAction(UIAction { [weak self] _ in self?.onEvent?(event) }, for: .touchUpInside)
    }

    private func letterKey(_ letter: String) -> KeyItem {
        let button = makeButton(letter.uppercased(), style: .letter, titleSize: 19)
        wire(button, .letter(letter))
        return (button, 1)
    }

    private func digitKey(_ digit: String, letters: String) -> KeyItem {
        let button = makeButton(digit, sub: letters, style: .letter)
        wire(button, .digit(digit))
        return (button, 1)
    }

    private func textKey(_ text: String) -> KeyItem {
        let button = makeButton(text, style: .letter, titleSize: 19)
        wire(button, .text(text))
        return (button, 1)
    }

    private func functionKey(_ title: String, event: IMEKeyEvent, weight: CGFloat) -> KeyItem {
        let button = makeButton(title, style: .function, titleSize: 14)
        wire(button, event)
        return (button, weight)
    }

    private func punctuationKey(weight: CGFloat) -> KeyItem {
        let button = makeButton("，。!", style: .function, titleSize: 14)
        wire(button, .punctuation)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handlePunctuationLongPress(_:)))
        longPress.minimumPressDuration = 0.4
        button.addGestureRecognizer(longPress)
        return (button, weight)
    }

    private func spaceKey(weight: CGFloat) -> KeyItem {
        let button = makeButton("空格", style: .space, titleSize: 14)
        wire(button, .space)
        return (button, weight)
    }

    private func enterKey(weight: CGFloat) -> KeyItem {
        let button = makeButton("换行", style: .enter, titleSize: 14)
        wire(button, .enter)
        return (button, weight)
    }

    private func languageKey(weight: CGFloat) -> KeyItem {
        let isEnglish = layoutMode == .english
        let button = makeButton(isEnglish ? "英" : "中", sub: isEnglish ? "中" : "EN", style: .function)
        wire(button, .toggleLanguage)
        return (button, weight)
    }

    private func backspaceKey() -> KeyItem {
        let button = makeButton("⌫", style: .function, titleSize: 19)
        button.addAction(UIAction { [weak self] _ in self?.beginBackspace() }, for: .touchDown)
        let endEvents: [UIControl.Event] = [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit]
        for event in endEvents {
            button.addAction(UIAction { [weak self] _ in self?.endBackspace() }, for: event)
        }
        return (button, 1.25)
    }

    private func globeKey(weight: CGFloat) -> KeyItem {
        let button = GlobeButton(type: .system)
        applyStyle(button, title: "◎", sub: nil, style: .function, titleSize: 18)
        button.addAction(UIAction { [weak self] _ in self?.onEvent?(.globeTap) }, for: .touchUpInside)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleGlobeLongPress(_:)))
        longPress.minimumPressDuration = 0.5
        button.addGestureRecognizer(longPress)
        globeButton = button
        return (button, weight)
    }

    private func spacer(weight: CGFloat) -> KeyItem {
        let view = UIView()
        view.backgroundColor = .clear
        return (view, weight)
    }

    // MARK: - Layouts

    private func rebuildKeys(state: IMEState, showGlobe: Bool) {
        cancelBackspaceTimer()

        var rows: [[KeyItem]] = []
        switch state.mode {
        case .chinese9:
            var row0: [KeyItem] = [punctuationKey(weight: 1), digitKey("2", letters: "ABC"), digitKey("3", letters: "DEF"), backspaceKey()]
            row0[3].weight = 1
            let row1: [KeyItem] = [
                functionKey("123", event: .symbols, weight: 1),
                digitKey("4", letters: "GHI"),
                digitKey("5", letters: "JKL"),
                digitKey("6", letters: "MNO")
            ]
            let row2: [KeyItem] = [
                languageKey(weight: 1),
                digitKey("7", letters: "PQRS"),
                digitKey("8", letters: "TUV"),
                digitKey("9", letters: "WXYZ")
            ]
            var row3: [KeyItem] = []
            if showGlobe {
                row3.append(globeKey(weight: 1))
                row3.append(spaceKey(weight: 2))
            } else {
                row3.append(spaceKey(weight: 2.2))
            }
            row3.append(enterKey(weight: 1))
            rows = [row0, row1, row2, row3]

        case .chinese26, .english:
            let top = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
            let mid = ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
            let bottom = ["z", "x", "c", "v", "b", "n", "m"]
            let row0: [KeyItem] = top.map { letterKey($0) }
            var row1: [KeyItem] = [spacer(weight: 0.5)]
            row1.append(contentsOf: mid.map { letterKey($0) })
            row1.append(spacer(weight: 0.5))
            var row2: [KeyItem] = [languageKey(weight: 1.25)]
            row2.append(contentsOf: bottom.map { letterKey($0) })
            row2.append(backspaceKey())
            row2[row2.count - 1].weight = 1.35
            var row3: [KeyItem] = [
                functionKey("123", event: .symbols, weight: 1.15)
            ]
            if showGlobe { row3.append(globeKey(weight: 1.05)) }
            row3.append(punctuationKey(weight: 1.15))
            row3.append(spaceKey(weight: showGlobe ? 3.0 : 3.4))
            row3.append(enterKey(weight: 1.55))
            rows = [row0, row1, row2, row3]

        case .symbols:
            let row0: [KeyItem] = [textKey("1"), textKey("2"), textKey("3"), backspaceKey()]
            let row1: [KeyItem] = [textKey("4"), textKey("5"), textKey("6"), textKey("-")]
            let row2: [KeyItem] = [textKey("7"), textKey("8"), textKey("9"), textKey("，")]
            var row3: [KeyItem] = [
                functionKey("返回", event: .backToLetters, weight: 1.2),
                textKey("0")
            ]
            row3.append(spaceKey(weight: 1.65))
            row3.append(enterKey(weight: 1.2))
            rows = [row0, row1, row2, row3]
        }
        keyPanel.setRows(rows)
    }

    // MARK: - Gestures / repeat

    @objc private func handlePunctuationLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        onEvent?(.punctuationLong)
    }

    @objc private func handleGlobeLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        let event = (gesture.view as? GlobeButton)?.lastEvent
        onEvent?(.globeLong(event))
    }

    private func beginBackspace() {
        backspaceActive = true
        backspaceDidRepeat = false
        cancelBackspaceTimer()
        let start = Timer(timeInterval: 0.42, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.backspaceDidRepeat = true
            self.onEvent?(.backspace)
            let repeatTimer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
                self?.onEvent?(.backspace)
            }
            self.backspaceTimer = repeatTimer
            RunLoop.main.add(repeatTimer, forMode: .common)
        }
        backspaceTimer = start
        RunLoop.main.add(start, forMode: .common)
    }

    private func endBackspace() {
        guard backspaceActive else { return }
        backspaceActive = false
        cancelBackspaceTimer()
        if !backspaceDidRepeat {
            onEvent?(.backspace)
        }
    }

    private func cancelBackspaceTimer() {
        backspaceTimer?.invalidate()
        backspaceTimer = nil
    }
}
