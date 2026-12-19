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
    case clearInput
    case switchLayout
    case switchNineKey
    case pickPinyin
    case openAI
    case selectFirstSyllable(String?)
    case resetComposition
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

/// 候选条（参考 Lovekey 打字界面）：首候选白底蓝字大字卡片，其余黑字，右侧 ⌄ 翻页
final class CandidateBarView: UIView {
    var onEvent: ((IMEKeyEvent) -> Void)?

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private let moreButton = UIButton(type: .system)

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceHorizontal = false
        scroll.setContentHuggingPriority(.defaultLow, for: .horizontal)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        scroll.addSubview(stack)

        moreButton.translatesAutoresizingMaskIntoConstraints = false
        let symbol = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        moreButton.setImage(UIImage(systemName: "chevron.down", withConfiguration: symbol), for: .normal)
        moreButton.tintColor = Theme.mutedText
        moreButton.addAction(UIAction { [weak self] _ in
            self?.onEvent?(.nextPage)
        }, for: .touchUpInside)

        addSubview(scroll)
        addSubview(moreButton)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            scroll.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -2),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            moreButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            moreButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            moreButton.widthAnchor.constraint(equalToConstant: 22),
            moreButton.heightAnchor.constraint(equalToConstant: 34)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(candidates: [Candidate], page: Int, pageCount: Int) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        scroll.setContentOffset(.zero, animated: false)
        if candidates.isEmpty {
            moreButton.isHidden = true
            let label = UILabel()
            label.text = "输入拼音开始打字"
            label.font = .systemFont(ofSize: 13, weight: .regular)
            label.textColor = Theme.mutedText
            stack.addArrangedSubview(label)
            return
        }
        moreButton.isHidden = false

        for (index, candidate) in candidates.enumerated() {
            let isFirst = index == 0
            let button = UIButton(type: .system)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.tag = index
            var cfg = UIButton.Configuration.plain()
            cfg.title = candidate.text
            cfg.contentInsets = NSDirectionalEdgeInsets(
                top: isFirst ? 6 : 4,
                leading: isFirst ? 14 : 8,
                bottom: isFirst ? 6 : 4,
                trailing: isFirst ? 14 : 8
            )
            cfg.titleLineBreakMode = .byTruncatingTail
            let textColor = isFirst ? Theme.accent : Theme.keyLetterText
            let fontSize: CGFloat = isFirst ? 20 : 19
            let weight: UIFont.Weight = isFirst ? .semibold : .medium
            cfg.baseForegroundColor = textColor
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: fontSize, weight: weight)
                out.foregroundColor = textColor
                return out
            }
            button.configuration = cfg
            if isFirst {
                button.backgroundColor = Theme.panel
                button.layer.cornerRadius = 14
                button.layer.shadowColor = UIColor.black.cgColor
                button.layer.shadowOpacity = 0.08
                button.layer.shadowOffset = CGSize(width: 0, height: 1.5)
                button.layer.shadowRadius = 3
            }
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

/// 九宫格左侧拼音栏：竖排显示当前数字串可匹配的首音节（min / nin / mi / ni）
final class PinyinColumnView: UIView {
    var onSelect: ((String?) -> Void)?

    private let stack = UIStackView()
    private var options: [String] = []
    private var selected: String?

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = Theme.keyFunction
        layer.cornerRadius = 12

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 2
        stack.distribution = .fill
        stack.alignment = .fill
        addSubview(stack)
        // 左列跨三行高度：选项作为一组整体垂直居中，不再用 fillEqually 拉伸到上/下边缘
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 4),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -4),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(options newOptions: [String], selected newSelected: String?) {
        guard newOptions != options || newSelected != selected else { return }
        options = newOptions
        selected = newSelected
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if newOptions.isEmpty {
            let label = UILabel()
            label.text = "拼音"
            label.font = .systemFont(ofSize: 13, weight: .medium)
            label.textColor = Theme.mutedText
            label.textAlignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            label.heightAnchor.constraint(equalToConstant: 34).isActive = true
            stack.addArrangedSubview(label)
            return
        }
        for option in newOptions.prefix(4) {
            let button = UIButton(type: .system)
            button.setTitle(option, for: .normal)
            let isSelected = (option == newSelected)
            button.setTitleColor(isSelected ? Theme.accent : Theme.keyFunctionText, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 15, weight: isSelected ? .bold : .medium)
            button.titleLabel?.textAlignment = .center
            button.contentHorizontalAlignment = .center
            button.contentVerticalAlignment = .center
            button.backgroundColor = isSelected ? Theme.accent.withAlphaComponent(0.10) : .clear
            button.layer.cornerRadius = 8
            button.translatesAutoresizingMaskIntoConstraints = false
            button.heightAnchor.constraint(equalToConstant: 34).isActive = true
            button.addAction(UIAction { [weak self] _ in
                let next: String? = (self?.selected == option) ? nil : option
                self?.onSelect?(next)
            }, for: .touchUpInside)
            stack.addArrangedSubview(button)
        }
    }
}

typealias KeyItem = (view: UIView, weight: CGFloat)

struct GridCellSpec {
    let row: Int
    let col: Int
    let colSpan: Int
    let rowSpan: Int
    let item: KeyItem
}

/// 手动 frame 布局的按键面板：
/// - 常规模式：每行按权重分宽度，行高均分
/// - 九宫格：5 列网格，支持「发送」键纵向跨两行、空格横向跨两列
final class KeyPanelView: UIView {
    private var rows: [[KeyItem]] = []
    private var rowCount = 0

    private var isGrid = false
    private var gridColumns: [CGFloat] = []
    private var gridRowCount = 0
    private var gridCells: [GridCellSpec] = []

    private let spacing: CGFloat = 5

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        if isGrid, !gridColumns.isEmpty, gridRowCount > 0 {
            layoutGrid()
        } else if rowCount > 0 {
            layoutRows()
        }
    }

    private func layoutRows() {
        guard rowCount > 0 else { return }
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

    private func layoutGrid() {
        let colCount = gridColumns.count
        let totalWeight = gridColumns.reduce(CGFloat(0)) { $0 + $1 }
        guard totalWeight > 0 else { return }
        let availableWidth = bounds.width - spacing * CGFloat(max(0, colCount - 1))
        let colWidths = gridColumns.map { availableWidth * $0 / totalWeight }
        let rowHeight = (bounds.height - spacing * CGFloat(max(0, gridRowCount - 1))) / CGFloat(max(1, gridRowCount))

        for cell in gridCells {
            guard cell.col < colCount else { continue }
            let endCol = min(colCount, cell.col + max(1, cell.colSpan))
            let x = colWidths[..<cell.col].reduce(CGFloat(0)) { $0 + $1 } + spacing * CGFloat(cell.col)
            let width = colWidths[cell.col..<endCol].reduce(CGFloat(0)) { $0 + $1 }
                + spacing * CGFloat(max(0, endCol - cell.col - 1))
            let y = CGFloat(cell.row) * (rowHeight + spacing)
            let height = rowHeight * CGFloat(max(1, cell.rowSpan))
                + spacing * CGFloat(max(0, cell.rowSpan - 1))
            cell.item.view.frame = CGRect(x: x, y: y, width: max(0, width), height: max(0, height))
        }
    }

    func setRows(_ newRows: [[KeyItem]]) {
        subviews.forEach { $0.removeFromSuperview() }
        isGrid = false
        gridColumns = []
        gridCells = []
        gridRowCount = 0
        rows = newRows
        rowCount = newRows.count
        for row in newRows {
            for item in row { addSubview(item.view) }
        }
        setNeedsLayout()
    }

    func setGrid(columnWeights: [CGFloat], rows rowTotal: Int, cells: [GridCellSpec]) {
        subviews.forEach { $0.removeFromSuperview() }
        rows = []
        rowCount = 0
        isGrid = true
        gridColumns = columnWeights
        gridRowCount = rowTotal
        gridCells = cells
        for cell in cells { addSubview(cell.item.view) }
        setNeedsLayout()
    }
}

/// 键盘主面板：候选条（36pt）+ 九宫格 / 26 键 / 数字符号页
final class IMEKeyboardView: UIView {
    var onEvent: ((IMEKeyEvent) -> Void)?

    private let candidateBar = CandidateBarView()
    private let keyPanel = KeyPanelView()
    private let pinyinColumn = PinyinColumnView()
    private var candidateHeightConstraint: NSLayoutConstraint!
    private var keyTopConstraint: NSLayoutConstraint!

    private var renderedMode: IMEInputMode?
    private var renderedGlobe: Bool?
    private var renderedEnterTitle: String?
    private var globeButton = GlobeButton(type: .system)

    private var backspaceTimer: Timer?
    private var backspaceActive = false
    private var backspaceDidRepeat = false

    var globeSourceView: UIView { globeButton }

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        candidateBar.translatesAutoresizingMaskIntoConstraints = false
        keyPanel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(candidateBar)
        addSubview(keyPanel)

        candidateBar.onEvent = { [weak self] event in self?.onEvent?(event) }
        pinyinColumn.onSelect = { [weak self] syllable in
            self?.onEvent?(.selectFirstSyllable(syllable))
        }

        candidateHeightConstraint = candidateBar.heightAnchor.constraint(equalToConstant: 42)
        keyTopConstraint = keyPanel.topAnchor.constraint(equalTo: candidateBar.bottomAnchor, constant: 5)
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

    func render(state: IMEState, showGlobe: Bool, enterTitle: String = "换行") {
        if renderedMode != state.mode || renderedGlobe != showGlobe || renderedEnterTitle != enterTitle {
            renderedMode = state.mode
            renderedGlobe = showGlobe
            renderedEnterTitle = enterTitle
            rebuildKeys(state: state, showGlobe: showGlobe, enterTitle: enterTitle)
        }
        let showBar = state.isChinese
        candidateBar.isHidden = !showBar
        candidateHeightConstraint.constant = showBar ? 42 : 0
        keyTopConstraint.constant = showBar ? 4 : 0
        candidateBar.update(
            candidates: state.pageCandidates,
            page: state.page,
            pageCount: state.pageCount
        )
        pinyinColumn.update(options: state.firstSyllableOptions, selected: state.forcedFirstSyllable)
    }

    // MARK: - Key factory

    private enum KeyStyle {
        case letter
        case function
        case space
        case enter
        case accent
    }

    private func styleColors(_ style: KeyStyle) -> (bg: UIColor, fg: UIColor) {
        switch style {
        case .letter:
            return (Theme.keyLetter, Theme.keyLetterText)
        case .function:
            return (Theme.keyFunction, Theme.keyFunctionText)
        case .space:
            return (Theme.keyLetter, Theme.keyLetterText)
        case .enter:
            return (Theme.keySend, .white)
        case .accent:
            return (Theme.accent, .white)
        }
    }

    private func applyStyle(
        _ button: UIButton,
        title: String? = nil,
        imageName: String? = nil,
        style: KeyStyle,
        titleSize: CGFloat? = nil
    ) {
        let colors = styleColors(style)
        var cfg = UIButton.Configuration.filled()
        cfg.baseBackgroundColor = colors.bg
        cfg.baseForegroundColor = colors.fg
        cfg.cornerStyle = .fixed
        cfg.background.cornerRadius = 12
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 2, bottom: 0, trailing: 2)
        cfg.titleLineBreakMode = .byTruncatingTail

        if let title {
            cfg.title = title
            let size: CGFloat = titleSize ?? (style == .letter ? 18 : 15)
            let weight: UIFont.Weight = (style == .enter || style == .accent) ? .semibold : .medium
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: size, weight: weight)
                return out
            }
        }
        if let imageName {
            let pointSize = titleSize ?? 18
            let symbol = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            cfg.image = UIImage(systemName: imageName, withConfiguration: symbol)
            cfg.preferredSymbolConfigurationForImage = symbol
        }
        button.configuration = cfg
        button.titleLabel?.numberOfLines = 1
        button.titleLabel?.textAlignment = .center
        button.translatesAutoresizingMaskIntoConstraints = true
        button.layer.shadowColor = UIColor.black.cgColor
        let strong = style == .enter || style == .accent
        button.layer.shadowOpacity = strong ? 0.16 : 0.10
        button.layer.shadowOffset = CGSize(width: 0, height: 1.5)
        button.layer.shadowRadius = strong ? 3 : 1.5
        button.layer.masksToBounds = false
    }

    private func makeButton(
        _ title: String? = nil,
        imageName: String? = nil,
        style: KeyStyle,
        titleSize: CGFloat? = nil
    ) -> UIButton {
        let button = UIButton(type: .system)
        applyStyle(button, title: title, imageName: imageName, style: style, titleSize: titleSize)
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

    /// 九宫格字母键：大字显示字母（ABC / DEF …），数字只作为输入编码
    private func digitKey(_ digit: String, letters: String) -> KeyItem {
        let button = makeButton(letters, style: .letter, titleSize: 18)
        wire(button, .digit(digit))
        return (button, 1.15)
    }

    private func textKey(_ text: String) -> KeyItem {
        let button = makeButton(text, style: .letter, titleSize: 19)
        wire(button, .text(text))
        return (button, 1)
    }

    private func functionKey(_ title: String, event: IMEKeyEvent, weight: CGFloat = 1, titleSize: CGFloat = 15) -> KeyItem {
        let button = makeButton(title, style: .function, titleSize: titleSize)
        wire(button, event)
        return (button, weight)
    }

    private func punctuationKey(weight: CGFloat = 1) -> KeyItem {
        let button = makeButton("，", style: .letter, titleSize: 22)
        wire(button, .punctuation)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handlePunctuationLongPress(_:)))
        longPress.minimumPressDuration = 0.4
        button.addGestureRecognizer(longPress)
        return (button, weight)
    }

    private func spaceKey(weight: CGFloat = 1) -> KeyItem {
        let button = makeButton("空格", style: .space, titleSize: 15)
        wire(button, .space)
        return (button, weight)
    }

    private func enterKey(title: String, weight: CGFloat = 1) -> KeyItem {
        let button = makeButton(title, style: .enter, titleSize: 16)
        wire(button, .enter)
        return (button, weight)
    }

    private func languageKey(weight: CGFloat = 1) -> KeyItem {
        let button = makeButton("中/英", style: .function, titleSize: 14)
        wire(button, .toggleLanguage)
        return (button, weight)
    }

    private func backspaceKey(weight: CGFloat = 1) -> KeyItem {
        let button = makeButton(imageName: "delete.left", style: .function, titleSize: 18)
        button.addAction(UIAction { [weak self] _ in self?.beginBackspace() }, for: .touchDown)
        let endEvents: [UIControl.Event] = [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit]
        for event in endEvents {
            button.addAction(UIAction { [weak self] _ in self?.endBackspace() }, for: event)
        }
        return (button, weight)
    }

    private func globeKey(weight: CGFloat = 1) -> KeyItem {
        let button = GlobeButton(type: .system)
        applyStyle(button, imageName: "globe", style: .function, titleSize: 18)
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

    private func rebuildKeys(state: IMEState, showGlobe: Bool, enterTitle: String) {
        cancelBackspaceTimer()

        switch state.mode {
        case .chinese9:
            // 参考 Lovekey 打字界面：5 列 × 4 行
            // 左列：拼音候选竖栏（跨 3 行）+ 底部「符号」
            // 中三列：'词 / ABC / DEF；GHI / JKL / MNO；PQRS / TUV / WXYZ；123 / 空格 / 中英
            // 右列：⌫ / 重输 / 确定（跨两行）
            let columns: [CGFloat] = [0.84, 1.06, 1.06, 1.06, 0.86]
            var cells: [GridCellSpec] = []
            func add(_ row: Int, _ col: Int, _ item: KeyItem, colSpan: Int = 1, rowSpan: Int = 1) {
                cells.append(GridCellSpec(row: row, col: col, colSpan: colSpan, rowSpan: rowSpan, item: item))
            }
            // 左列拼音栏
            add(0, 0, (pinyinColumn, 1), rowSpan: 3)
            // 左下：常用逗号，点一下直接输入「，」，长按可选其它标点
            add(3, 0, punctuationKey())
            // 第 1 行：AI 切换键（原「'词」改为直接进 AI 面板）
            let aiButton = makeButton("AI", style: .accent, titleSize: 16)
            wire(aiButton, .openAI)
            add(0, 1, (aiButton, 1))
            add(0, 2, digitKey("2", letters: "ABC"))
            add(0, 3, digitKey("3", letters: "DEF"))
            add(0, 4, backspaceKey(weight: 1))
            // 第 2 行
            add(1, 1, digitKey("4", letters: "GHI"))
            add(1, 2, digitKey("5", letters: "JKL"))
            add(1, 3, digitKey("6", letters: "MNO"))
            add(1, 4, functionKey("重输", event: .resetComposition, titleSize: 14))
            // 第 3 行 + 底部
            add(2, 1, digitKey("7", letters: "PQRS"))
            add(2, 2, digitKey("8", letters: "TUV"))
            add(2, 3, digitKey("9", letters: "WXYZ"))
            add(2, 4, functionKey("确定", event: .enter, titleSize: 16), rowSpan: 2)
            add(3, 1, functionKey("123", event: .symbols, titleSize: 15))
            add(3, 2, spaceKey(), colSpan: 1)
            add(3, 3, functionKey("中/英", event: .toggleLanguage, titleSize: 13))

            keyPanel.setGrid(columnWeights: columns, rows: 4, cells: cells)

        case .chinese26, .english:
            let top = ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"]
            let mid = ["a", "s", "d", "f", "g", "h", "j", "k", "l"]
            let bottom = ["z", "x", "c", "v", "b", "n", "m"]
            let row0: [KeyItem] = top.map { letterKey($0) }
            var row1: [KeyItem] = [spacer(weight: 0.5)]
            row1.append(contentsOf: mid.map { letterKey($0) })
            row1.append(spacer(weight: 0.5))

            var row2: [KeyItem] = []
            if state.mode == .english {
                row2.append(languageKey(weight: 1.25))
            } else {
                row2.append(functionKey("九宫", event: .switchNineKey, weight: 1.2, titleSize: 14))
            }
            row2.append(contentsOf: bottom.map { letterKey($0) })
            row2.append(backspaceKey(weight: 1.35))

            var row3: [KeyItem] = [
                functionKey("123", event: .symbols, weight: 1.05, titleSize: 14),
                functionKey("九宫", event: .switchNineKey, weight: 1.0, titleSize: 14)
            ]
            if state.mode == .chinese26 {
                row3.removeLast()
                row3.append(languageKey(weight: 1.0))
            }
            if showGlobe { row3.append(globeKey(weight: 0.95)) }
            row3.append(punctuationKey(weight: 1.05))
            row3.append(spaceKey(weight: 2.6))
            row3.append(enterKey(title: enterTitle, weight: 1.35))
            keyPanel.setRows([row0, row1, row2, row3])

        case .symbols:
            // 4 列等宽网格：所有行左右对齐，删除键跨两行，不再压缩第一行
            let columns: [CGFloat] = [1, 1, 1, 1]
            var cells: [GridCellSpec] = []
            func addCell(_ row: Int, _ col: Int, _ item: KeyItem, rowSpan: Int = 1) {
                cells.append(GridCellSpec(row: row, col: col, colSpan: 1, rowSpan: rowSpan, item: item))
            }
            addCell(0, 0, textKey("1"))
            addCell(0, 1, textKey("2"))
            addCell(0, 2, textKey("3"))
            addCell(0, 3, backspaceKey(), rowSpan: 2)
            addCell(1, 0, textKey("4"))
            addCell(1, 1, textKey("5"))
            addCell(1, 2, textKey("6"))
            addCell(2, 0, textKey("7"))
            addCell(2, 1, textKey("8"))
            addCell(2, 2, textKey("9"))
            addCell(2, 3, textKey("，"))
            addCell(3, 0, functionKey("返回", event: .backToLetters, titleSize: 14))
            addCell(3, 1, textKey("0"))
            addCell(3, 2, spaceKey())
            addCell(3, 3, enterKey(title: enterTitle))
            keyPanel.setGrid(columnWeights: columns, rows: 4, cells: cells)
        }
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
