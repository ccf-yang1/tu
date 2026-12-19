import UIKit

final class KeyboardViewController: UIInputViewController {

    // MARK: - State

    private let store = ConfigStore.shared
    private let coordinator = AICoordinator()
    private let writer = TextWriter()
    private let clipboard = ClipboardWatcher()
    private let ime = IMEState()
    private let imeView = IMEKeyboardView()

    private enum Layer {
        case base
        case ai
    }

    // 默认进入 AI 面板（顶栏左侧「键盘」可回到正常打字）
    private var layer: Layer = .ai
    private var aiTab: KeyboardTab = .reply
    private var lastAITab: KeyboardTab = .reply

    private var contextMessages: [String] = []
    private var draftSnapshot: String = ""
    private var selectedTextSnapshot: String = ""
    private var insightExpanded: Bool = false
    private var hasNewClipboard: Bool = false

    private var requestSucceeded = false
    private var effectiveFullAccess = true

    private var heightConstraint: NSLayoutConstraint!
    private var topBarHeightConstraint: NSLayoutConstraint!
    private var aiRenderWork: DispatchWorkItem?
    private var aiLastRenderAt = Date.distantPast
    private var lastAIStreamingRender = false
    private var toastWorkItem: DispatchWorkItem?
    private var plainTextView: UITextView?
    private var personaSheet: PersonaSheetView?
    private var languageToggleWork: DispatchWorkItem?

    // MARK: - Views

    private let rootStack = UIStackView()
    private let topBarHost = UIView()
    private let bodyHost = UIView()
    private let baseLayer = UIView()
    private let aiLayer = UIView()
    private let toastContainer = UIView()
    private let toastStack = UIStackView()
    private let toastLabel = UILabel()

    // AI 层持久化滚动容器（避免每次流式更新重建 ScrollView 导致无法滚动/位置丢失）
    private let aiHeaderHost = UIView()
    private let aiScroll = UIScrollView()
    private let aiContent = UIStackView()
    private var aiHeaderHeight: NSLayoutConstraint!
    private var pendingScrollReset = true

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshFullAccess()
        setupUI()
        imeView.onEvent = { [weak self] event in
            self?.handleIME(event)
        }
        coordinator.onChange = { [weak self] in
            self?.coordinatorChanged()
        }
        clipboard.onChanged = { [weak self] in
            self?.clipboardChanged()
        }
        refreshDraft()
        renderAll()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        store.reload()
        refreshFullAccess()
        refreshDraft()
        clipboard.start()
        renderAll()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let before = effectiveFullAccess
        refreshFullAccess()
        if before != effectiveFullAccess {
            renderAll()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clipboard.stop()
        ime.flush()
        languageToggleWork?.cancel()
        languageToggleWork = nil
        hidePersonaSheet(renderAfter: false)
        coordinator.cancel(keepPartial: true)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        refreshDraft()
        if layer == .base {
            renderIME()
        } else if !coordinator.isStreaming {
            renderAI()
        }
    }

    // MARK: - Access & Container

    /// 是否真的被系统放行：有完全访问（TCC 授权）或能写 App Group 容器（无完全访问时容器只读）。
    private var containerWritable: Bool {
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID) else {
            return false
        }
        let probe = dir.appendingPathComponent("kb-probe-\(UUID().uuidString).tmp")
        if (try? Data("1".utf8).write(to: probe)) != nil {
            try? FileManager.default.removeItem(at: probe)
            return true
        }
        return false
    }

    private func refreshFullAccess() {
        let writable = containerWritable
        effectiveFullAccess = hasFullAccess || writable || requestSucceeded
        KeyboardStatus.report(fullAccess: hasFullAccess, containerWritable: writable)
    }

    private var restrictedMode: Bool { !effectiveFullAccess }

    // MARK: - Setup

    private func setupUI() {
        view.backgroundColor = .clear

        let background = GradientBackgroundView()
        view.insertSubview(background, at: 0)
        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        heightConstraint = view.heightAnchor.constraint(equalToConstant: 300)
        heightConstraint.priority = UILayoutPriority(999)
        heightConstraint.isActive = true

        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.axis = .vertical
        rootStack.spacing = 4
        rootStack.alignment = .fill
        view.addSubview(rootStack)

        topBarHost.translatesAutoresizingMaskIntoConstraints = false
        bodyHost.translatesAutoresizingMaskIntoConstraints = false
        rootStack.addArrangedSubview(topBarHost)
        rootStack.addArrangedSubview(bodyHost)

        for host in [baseLayer, aiLayer] {
            host.translatesAutoresizingMaskIntoConstraints = false
            bodyHost.addSubview(host)
            NSLayoutConstraint.activate([
                host.topAnchor.constraint(equalTo: bodyHost.topAnchor),
                host.bottomAnchor.constraint(equalTo: bodyHost.bottomAnchor),
                host.leadingAnchor.constraint(equalTo: bodyHost.leadingAnchor),
                host.trailingAnchor.constraint(equalTo: bodyHost.trailingAnchor)
            ])
        }
        aiLayer.isHidden = true

        topBarHeightConstraint = topBarHost.heightAnchor.constraint(equalToConstant: 34)
        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            rootStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            rootStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 4),
            rootStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            topBarHeightConstraint
        ])

        // Toast
        toastContainer.translatesAutoresizingMaskIntoConstraints = false
        toastContainer.backgroundColor = UIColor.label.withAlphaComponent(0.86)
        toastContainer.layer.cornerRadius = 15
        toastContainer.isHidden = true
        toastLabel.font = .systemFont(ofSize: 12, weight: .medium)
        toastLabel.textColor = .systemBackground
        toastLabel.numberOfLines = 1
        toastStack.translatesAutoresizingMaskIntoConstraints = false
        toastStack.axis = .horizontal
        toastStack.spacing = 8
        toastStack.alignment = .center
        toastStack.addArrangedSubview(toastLabel)
        toastContainer.addSubview(toastStack)
        view.addSubview(toastContainer)
        NSLayoutConstraint.activate([
            toastContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14),
            toastContainer.heightAnchor.constraint(greaterThanOrEqualToConstant: 30),
            toastStack.topAnchor.constraint(equalTo: toastContainer.topAnchor, constant: 5),
            toastStack.bottomAnchor.constraint(equalTo: toastContainer.bottomAnchor, constant: -5),
            toastStack.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 12),
            toastStack.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -8)
        ])
    }

    private func setHeight(_ target: CGFloat) {
        guard heightConstraint.constant != target else { return }
        heightConstraint.constant = target
        if view.window != nil {
            UIView.animate(withDuration: 0.18) { [weak self] in
                self?.view.layoutIfNeeded()
            }
        } else {
            view.layoutIfNeeded()
        }
    }

    private let baseKeyboardHeight: CGFloat = 300
    private let aiKeyboardHeight: CGFloat = 356

    private func renderAll() {
        aiRenderWork?.cancel()
        aiRenderWork = nil
        lastAIStreamingRender = false
        if layer == .base {
            setHeight(baseKeyboardHeight)
            baseLayer.isHidden = false
            aiLayer.isHidden = true
            topBarHeightConstraint.constant = 34
        } else {
            // AI 面板更高：给输入内容 / 选区展示区和结果区留足高度
            setHeight(aiKeyboardHeight)
            baseLayer.isHidden = true
            aiLayer.isHidden = false
            // AI 顶栏（帮我回 / 帮我改 / 翻译）加高一点，更好点按
            topBarHeightConstraint.constant = 44
        }
        renderTopBar()
        if layer == .base {
            renderBase()
        } else {
            renderAI()
        }
    }

    // MARK: - Config Snapshots

    private func refreshDraft() {
        let proxy = textDocumentProxy
        // 输入框与选区都按完整内容快照，不再截取末尾，改写 / 翻译会处理全部文字
        draftSnapshot = proxy.documentContextBeforeInput ?? ""
        selectedTextSnapshot = proxy.selectedText ?? ""
    }

    /// 回车键文案：聊天类输入框（returnKeyType = send/done/go…）显示「发送」，其余显示「换行」
    private var returnKeyTitle: String {
        let type = textDocumentProxy.returnKeyType ?? .default
        switch type {
        case .send, .done, .go, .search, .join, .continue, .route, .emergencyCall:
            return "发送"
        default:
            return "换行"
        }
    }

    private func renderIME() {
        imeView.render(state: ime, showGlobe: needsInputModeSwitchKey, enterTitle: returnKeyTitle)
    }

    private func profileTitle() -> String {
        let object = store.selectedObject
        let persona = currentPersona()?.name ?? "未选"
        return "\(object.name) · \(persona)"
    }

    private func currentPersona() -> Persona? {
        let object = store.selectedObject
        if let personaID = object.personaID, let matched = store.config.personas.first(where: { $0.id == personaID }) {
            return matched
        }
        return store.config.persona(id: nil)
    }

    /// 输入语义（v3）：
    /// - 帮我回：只处理复制的消息（contextMessages 最后一条 = 最新对方消息，其余是上下文）
    /// - 帮我改 / 翻译：只处理输入框内容（选区优先，其次光标前草稿）
    private func buildInputs(tab: KeyboardTab) -> (input: String, context: [String]) {
        let draft = draftSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        let selection = selectedTextSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        switch tab {
        case .reply:
            if let latest = contextMessages.last?.trimmingCharacters(in: .whitespacesAndNewlines), !latest.isEmpty {
                return (latest, Array(contextMessages.dropLast()))
            }
            return ("", [])
        case .rewrite:
            let source = selection.isEmpty ? (draft.isEmpty ? "" : draftSnapshot) : selectedTextSnapshot
            return (source, [])
        case .translate:
            let source = selection.isEmpty ? (draft.isEmpty ? "" : draftSnapshot) : selectedTextSnapshot
            return (source, [])
        }
    }

    private func hasInput(for tab: KeyboardTab) -> Bool {
        let pair = buildInputs(tab: tab)
        return !pair.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func emptyInputHint(for tab: KeyboardTab) -> String {
        switch tab {
        case .reply: return "先在聊天里复制对方的消息（帮我回只处理复制的消息）"
        case .rewrite: return "先在输入框里打一段话或选中一句（帮我改只处理输入框内容）"
        case .translate: return "先在输入框里打或选中要翻译的内容（只处理输入框内容）"
        }
    }

    // MARK: - Clipboard

    private func clipboardChanged() {
        if store.config.general.autoReadClipboard {
            readClipboardIntoContext(announce: false)
        } else {
            hasNewClipboard = true
            renderTopBar()
        }
    }

    private func readClipboardIntoContext(announce: Bool = true) {
        guard let raw = clipboard.readText(), !raw.isEmpty else {
            hasNewClipboard = false
            renderTopBar()
            return
        }
        hasNewClipboard = false
        let general = store.config.general
        let limit = max(1, general.maxContextItems)
        let parts = ClipboardSplitter.messages(from: raw, limit: limit)
        if !general.keepContext {
            contextMessages = Array(parts.suffix(limit))
        } else {
            for part in parts where !contextMessages.contains(part) {
                contextMessages.append(part)
            }
            if contextMessages.count > limit {
                contextMessages.removeFirst(contextMessages.count - limit)
            }
        }
        renderTopBar()
        if layer == .base {
            renderIME()
        } else {
            renderAI()
        }
        if announce {
            showToast("已读取剪贴板 \(parts.count) 条消息", duration: 1.5)
        }
    }

    private func clearContext() {
        contextMessages.removeAll()
        if layer == .ai {
            renderAI()
        }
    }

    // MARK: - Top Bar

    private func renderTopBar() {
        topBarHost.subviews.forEach { $0.removeFromSuperview() }
        let bar: UIStackView

        if layer == .base {
            // 对象与人设合并为一个入口（都打开同一个对象与人设面板）
            let profileButton = UIFactory.pill(
                profileTitle(),
                foreground: Theme.accent,
                background: Theme.panel,
                fontSize: 11,
                insets: NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
            )
            profileButton.addAction(UIAction { [weak self] _ in
                self?.presentPersonaSheet()
            }, for: .touchUpInside)
            profileButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            profileButton.setContentHuggingPriority(.defaultHigh, for: .horizontal)

            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            var items: [UIView] = [profileButton, spacer]

            if hasNewClipboard {
                let readPill = UIFactory.pill(
                    "新剪贴板 · 读取",
                    foreground: .white,
                    background: Theme.accent,
                    fontSize: 11,
                    insets: NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
                )
                readPill.addAction(UIAction { [weak self] _ in
                    self?.readClipboardIntoContext()
                }, for: .touchUpInside)
                items.append(readPill)
            }

            let aiTitle = coordinator.hasResult ? "AI •" : "AI"
            let aiButton = UIFactory.pill(
                aiTitle,
                foreground: .white,
                background: Theme.accent,
                fontSize: 12,
                weight: .bold,
                insets: NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12)
            )
            aiButton.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                // 只打开 AI 面板，不自动发请求；点「开始生成」才请求
                self.openAI(tab: self.lastAITab)
            }, for: .touchUpInside)
            items.append(aiButton)

            let collapse = UIFactory.pill(
                "收起",
                foreground: Theme.mutedText,
                background: Theme.panel,
                fontSize: 11,
                insets: NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
            )
            collapse.addAction(UIAction { [weak self] _ in
                self?.dismissKeyboard()
            }, for: .touchUpInside)
            items.append(collapse)

            bar = UIFactory.hstack(items, spacing: 5)
        } else {
            // 顶栏按钮按使用频率分级：
            // 1) 模式切换（帮我回 / 帮我改 / 翻译）最常用 → 最高最宽，占满剩余空间
            // 2) 「切换」人设/对象次常用 → 中等宽度，只显示「切换」二字不占地方
            // 3) 「键盘」回到正常打字 → 中等偏小
            // 4) 「清空」低频 → 最小最矮
            let keyboardButton = UIFactory.pill(
                "键盘",
                foreground: Theme.accent,
                background: Theme.panel,
                fontSize: 12,
                weight: .semibold,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 11, bottom: 6, trailing: 11)
            )
            keyboardButton.addAction(UIAction { [weak self] _ in
                self?.exitAI(cancel: true)
            }, for: .touchUpInside)
            keyboardButton.setContentHuggingPriority(.required, for: .horizontal)
            keyboardButton.setContentCompressionResistancePriority(.required, for: .horizontal)
            keyboardButton.heightAnchor.constraint(equalToConstant: 32).isActive = true

            let clear = UIFactory.pill(
                "清空",
                foreground: Theme.mutedText,
                background: Theme.panel,
                fontSize: 10.5,
                weight: .medium,
                insets: NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
            )
            clear.addAction(UIAction { [weak self] _ in
                self?.clearInputBox()
            }, for: .touchUpInside)
            clear.setContentHuggingPriority(.required, for: .horizontal)
            clear.setContentCompressionResistancePriority(.required, for: .horizontal)
            clear.heightAnchor.constraint(equalToConstant: 28).isActive = true

            let segment = UISegmentedControl(items: KeyboardTab.allCases.map { $0.title })
            segment.translatesAutoresizingMaskIntoConstraints = false
            segment.selectedSegmentIndex = KeyboardTab.allCases.firstIndex(of: aiTab) ?? 0
            segment.backgroundColor = Theme.panel
            segment.selectedSegmentTintColor = Theme.accent
            segment.setTitleTextAttributes([
                .foregroundColor: Theme.mutedText,
                .font: UIFont.systemFont(ofSize: 12.5, weight: .medium)
            ], for: .normal)
            segment.setTitleTextAttributes([
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 12.5, weight: .semibold)
            ], for: .selected)
            segment.setContentHuggingPriority(.defaultLow, for: .horizontal)
            segment.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            segment.heightAnchor.constraint(equalToConstant: 34).isActive = true
            segment.addAction(UIAction { [weak self, weak segment] _ in
                guard let self else { return }
                self.aiTabChanged(index: segment?.selectedSegmentIndex ?? 0)
            }, for: .valueChanged)

            let profileButton = UIFactory.pill(
                "切换",
                foreground: Theme.accent,
                background: Theme.panel,
                fontSize: 12,
                weight: .semibold,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
            )
            profileButton.addAction(UIAction { [weak self] _ in
                self?.presentPersonaSheet()
            }, for: .touchUpInside)
            profileButton.setContentHuggingPriority(.required, for: .horizontal)
            profileButton.setContentCompressionResistancePriority(.required, for: .horizontal)
            profileButton.heightAnchor.constraint(equalToConstant: 32).isActive = true

            bar = UIFactory.hstack([keyboardButton, clear, segment, profileButton], spacing: 5)
        }

        topBarHost.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: topBarHost.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: topBarHost.trailingAnchor),
            bar.topAnchor.constraint(equalTo: topBarHost.topAnchor, constant: 3),
            bar.bottomAnchor.constraint(equalTo: topBarHost.bottomAnchor, constant: -3)
        ])
    }

    // MARK: - Base Layer (P1 九宫格 / 26 键拼音键盘)

    private func renderBase() {
        for sub in baseLayer.subviews where sub !== imeView {
            sub.removeFromSuperview()
        }
        if imeView.superview == nil {
            imeView.translatesAutoresizingMaskIntoConstraints = false
            baseLayer.addSubview(imeView)
            NSLayoutConstraint.activate([
                imeView.topAnchor.constraint(equalTo: baseLayer.topAnchor),
                imeView.leadingAnchor.constraint(equalTo: baseLayer.leadingAnchor),
                imeView.trailingAnchor.constraint(equalTo: baseLayer.trailingAnchor),
                imeView.bottomAnchor.constraint(equalTo: baseLayer.bottomAnchor)
            ])
        }
        imeView.isHidden = false
        renderIME()
    }

    // MARK: - IME Events

    private func handleIME(_ event: IMEKeyEvent) {
        switch event {
        case .digit(let digit):
            if ime.appendDigit(digit) {
                refreshIME()
            } else {
                showToast("拼音太长了，先选一个候选吧", duration: 1.4)
            }

        case .letter(let letter):
            if ime.mode == .english {
                textDocumentProxy.insertText(ime.capsLocked ? letter.uppercased() : letter)
            } else if ime.mode == .chinese26 {
                if ime.appendLetter(letter) {
                    refreshIME()
                } else {
                    showToast("拼音太长了，先选一个候选吧", duration: 1.4)
                }
            }

        case .text(let text):
            textDocumentProxy.insertText(text)

        case .backspace:
            if ime.deleteCompositionCharacter() {
                refreshIME()
            } else {
                textDocumentProxy.deleteBackward()
            }

        case .space:
            if ime.hasComposition {
                if let picked = ime.commitFirstCandidate() {
                    textDocumentProxy.insertText(picked.text)
                } else if let raw = ime.commitRaw() {
                    textDocumentProxy.insertText(raw)
                }
                refreshIME()
            } else {
                textDocumentProxy.insertText(" ")
            }

        case .enter:
            if ime.hasComposition {
                if let picked = ime.commitFirstCandidate() {
                    textDocumentProxy.insertText(picked.text)
                } else if let raw = ime.commitRaw() {
                    textDocumentProxy.insertText(raw)
                }
                refreshIME()
            }
            textDocumentProxy.insertText("\n")

        case .punctuation:
            if ime.hasComposition, let picked = ime.commitFirstCandidate() {
                textDocumentProxy.insertText(picked.text)
                textDocumentProxy.insertText(ime.punctuation)
                refreshIME()
            } else {
                textDocumentProxy.insertText(ime.mode == .english ? "." : ime.punctuation)
            }

        case .punctuationLong:
            showPunctuationMenu()

        case .toggleLanguage:
            handleLanguageToggle()

        case .symbols:
            ime.toggleSymbols()
            refreshIME()

        case .backToLetters:
            ime.toggleSymbols()
            refreshIME()

        case .clearInput:
            clearInputBox()

        case .switchLayout:
            ime.toggleChineseLayout()
            refreshIME()

        case .switchNineKey:
            ime.switchToNineKey()
            refreshIME()

        case .pickPinyin:
            showPinyinPicker()

        case .globeTap:
            advanceToNextInputMode()

        case .globeLong(let uiEvent):
            if let uiEvent {
                handleInputModeList(from: imeView.globeSourceView, with: uiEvent)
            } else {
                advanceToNextInputMode()
            }

        case .candidate(let index):
            if let picked = ime.pickCandidate(atPageIndex: index) {
                textDocumentProxy.insertText(picked.text)
                refreshIME()
            }

        case .candidateLong(let index):
            if ime.demoteCandidate(atPageIndex: index) {
                refreshIME()
                showToast("已降低该候选排序", duration: 1.4)
            }

        case .nextPage:
            ime.nextPage()
            refreshIME()

        case .raw:
            if let raw = ime.commitRaw() {
                textDocumentProxy.insertText(raw)
                refreshIME()
            }
        }
    }

    private func refreshIME() {
        guard layer == .base else { return }
        renderIME()
    }

    /// 中/英切换：英文模式内 0.26s 内连点两下 = 大写锁定
    private func handleLanguageToggle() {
        if ime.mode == .english {
            if let pending = languageToggleWork {
                pending.cancel()
                languageToggleWork = nil
                ime.capsLocked.toggle()
                renderIME()
                showToast(ime.capsLocked ? "大写锁定已开启" : "大写已关闭", duration: 1.1)
                return
            }
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.languageToggleWork = nil
                self.ime.capsLocked = false
                self.ime.toggleLanguage()
                self.refreshIME()
            }
            languageToggleWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: work)
        } else {
            languageToggleWork?.cancel()
            languageToggleWork = nil
            ime.toggleLanguage()
            refreshIME()
        }
    }

    /// 清空输入框内容：清掉选区与光标前后文本（上限 4000 字，避免极端长文本卡主线程）
    private func clearInputBox() {
        ime.clearComposition()
        let proxy = textDocumentProxy
        if let selected = proxy.selectedText, !selected.isEmpty {
            proxy.deleteBackward()
        }
        let before = proxy.documentContextBeforeInput?.count ?? 0
        let after = proxy.documentContextAfterInput?.count ?? 0
        if after > 0 {
            // 先把光标移到末尾，再统一向前删除
            proxy.adjustTextPosition(byCharacterOffset: after)
        }
        let total = min(4000, before + after)
        var deleted = 0
        while deleted < total {
            proxy.deleteBackward()
            deleted += 1
        }
        refreshDraft()
        if layer == .base {
            renderIME()
        } else {
            renderAI()
        }
        showToast("已清空输入框", duration: 1.4)
    }

    private func showPunctuationMenu() {
        let options = ["，", "。", "！", "？", "、", "…", "~", "@"]
        let sheet = UIAlertController(title: "常用标点", message: nil, preferredStyle: .actionSheet)
        for mark in options {
            let title = (mark == ime.punctuation ? "✓ " : "") + mark
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                self.ime.setPunctuation(mark)
                self.textDocumentProxy.insertText(mark)
                self.refreshIME()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: 30, y: view.bounds.maxY - 40, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func showPinyinPicker() {
        guard ime.mode == .chinese9, ime.hasComposition else {
            showToast("先输入拼音再选拼音", duration: 1.5)
            return
        }
        let options = ime.pinyinOptions
        guard !options.isEmpty else {
            showToast("当前没有可选的拼音", duration: 1.5)
            return
        }
        let sheet = UIAlertController(title: "选拼音", message: "当前输入 \(ime.composing)", preferredStyle: .actionSheet)
        let allTitle = (ime.pinyinFilter == nil ? "✓ " : "") + "全部候选"
        sheet.addAction(UIAlertAction(title: allTitle, style: .default) { [weak self] _ in
            guard let self else { return }
            self.ime.setPinyinFilter(nil)
            self.refreshIME()
        })
        for option in options {
            let title = (ime.pinyinFilter == option ? "✓ " : "") + option
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                self.ime.setPinyinFilter(option)
                self.refreshIME()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: 60, y: view.bounds.maxY - 44, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    // MARK: - Layer Transitions

    private func openAI(tab: KeyboardTab) {
        refreshDraft()
        lastAITab = tab
        aiTab = tab
        insightExpanded = false
        layer = .ai
        pendingScrollReset = true
        coordinator.setTab(tab)
        renderAll()
    }

    private func aiTabChanged(index: Int) {
        let all = KeyboardTab.allCases
        let tab = all[max(0, min(index, all.count - 1))]
        guard tab != aiTab else { return }
        refreshDraft()
        lastAITab = tab
        aiTab = tab
        insightExpanded = false
        pendingScrollReset = true
        coordinator.setTab(tab)
        renderAll()
    }

    private func exitAI(cancel: Bool) {
        layer = .base
        pendingScrollReset = true
        aiRenderWork?.cancel()
        aiRenderWork = nil
        lastAIStreamingRender = false
        if cancel {
            coordinator.cancel(keepPartial: true)
        }
        renderAll()
    }

    // MARK: - Generation

    private func startGeneration(trigger: Trigger) {
        guard !restrictedMode else {
            showToast("未开启「允许完全访问」，AI 暂不可用（打字仍可用）", duration: 2.5)
            renderAI()
            return
        }
        refreshDraft()
        let pair = buildInputs(tab: aiTab)
        guard !pair.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            coordinator.showIdle(tab: aiTab)
            showToast(emptyInputHint(for: aiTab), duration: 2.5)
            return
        }
        guard let persona = currentPersona() else {
            showToast("还没有可用人设，请到主 App 添加", duration: 2.5)
            return
        }
        guard let model = store.config.model(for: persona) else {
            showToast("请先在主 App 配置模型", duration: 2.5)
            return
        }
        let base = model.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = model.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, !key.isEmpty, !modelName.isEmpty, model.chatCompletionsURL() != nil else {
            showToast("模型配置不完整，请到主 App 填写", duration: 2.5)
            return
        }

        insightExpanded = false
        pendingScrollReset = true
        let request = GenerateRequest(
            tab: aiTab,
            input: pair.input,
            context: pair.context,
            persona: persona,
            object: store.selectedObject,
            model: model,
            config: store.config,
            translateTarget: store.config.general.translateTarget
        )
        coordinator.handle(trigger, request: request)
    }

    private func coordinatorChanged() {
        guard isViewLoaded else { return }
        if case .done = coordinator.state {
            requestSucceeded = true
            refreshFullAccess()
        }
        guard layer == .ai else {
            renderTopBar()
            return
        }
        if coordinator.isStreaming {
            // 流式逐 token 回调：首次立即渲染，后续最多 ~8fps 合并刷新，避免主线程被重建 UI 拖死
            if !lastAIStreamingRender {
                lastAIStreamingRender = true
                aiRenderWork?.cancel()
                aiRenderWork = nil
                aiLastRenderAt = Date()
                renderAI()
            } else {
                scheduleAIStreamRender()
            }
        } else {
            lastAIStreamingRender = false
            aiRenderWork?.cancel()
            aiRenderWork = nil
            aiLastRenderAt = Date()
            renderAI()
        }
    }

    private func scheduleAIStreamRender() {
        guard aiRenderWork == nil else { return }
        let interval = 0.12
        let elapsed = Date().timeIntervalSince(aiLastRenderAt)
        let delay = max(0.01, interval - elapsed)
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.aiRenderWork = nil
            guard self.layer == .ai, self.coordinator.isStreaming else { return }
            self.aiLastRenderAt = Date()
            self.renderAI()
        }
        aiRenderWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - AI Layer

    private func ensureAILayout() {
        guard aiScroll.superview !== aiLayer else { return }
        aiLayer.subviews.forEach { $0.removeFromSuperview() }

        aiHeaderHost.translatesAutoresizingMaskIntoConstraints = false
        aiHeaderHost.backgroundColor = .clear
        aiLayer.addSubview(aiHeaderHost)

        aiScroll.translatesAutoresizingMaskIntoConstraints = false
        aiScroll.showsVerticalScrollIndicator = true
        aiScroll.alwaysBounceVertical = true
        aiScroll.isDirectionalLockEnabled = true
        aiScroll.delaysContentTouches = true
        aiScroll.canCancelContentTouches = true
        aiScroll.contentInsetAdjustmentBehavior = .never
        aiLayer.addSubview(aiScroll)

        aiContent.translatesAutoresizingMaskIntoConstraints = false
        aiContent.axis = .vertical
        aiContent.spacing = 6
        aiContent.alignment = .fill
        aiScroll.addSubview(aiContent)

        aiHeaderHeight = aiHeaderHost.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            aiHeaderHost.topAnchor.constraint(equalTo: aiLayer.topAnchor, constant: 2),
            aiHeaderHost.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            aiHeaderHost.trailingAnchor.constraint(equalTo: aiLayer.trailingAnchor),
            aiHeaderHeight,
            aiScroll.topAnchor.constraint(equalTo: aiHeaderHost.bottomAnchor, constant: 2),
            aiScroll.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            aiScroll.trailingAnchor.constraint(equalTo: aiLayer.trailingAnchor),
            aiScroll.bottomAnchor.constraint(equalTo: aiLayer.bottomAnchor),
            aiContent.topAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.topAnchor, constant: 2),
            aiContent.bottomAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.bottomAnchor, constant: -4),
            aiContent.leadingAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.leadingAnchor),
            aiContent.trailingAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.trailingAnchor),
            aiContent.widthAnchor.constraint(equalTo: aiScroll.frameLayoutGuide.widthAnchor)
        ])
    }

    private func updateAIHeader() {
        aiHeaderHost.subviews.forEach { $0.removeFromSuperview() }
        if aiTab == .translate {
            let row = makeTranslateRow()
            aiHeaderHost.addSubview(row)
            NSLayoutConstraint.activate([
                row.topAnchor.constraint(equalTo: aiHeaderHost.topAnchor),
                row.leadingAnchor.constraint(equalTo: aiHeaderHost.leadingAnchor),
                row.trailingAnchor.constraint(equalTo: aiHeaderHost.trailingAnchor),
                row.heightAnchor.constraint(equalToConstant: 34)
            ])
            aiHeaderHeight.constant = 36
        } else {
            aiHeaderHeight.constant = 0
        }
    }

    private func renderAI() {
        plainTextView = nil

        if restrictedMode {
            aiLayer.subviews.forEach { $0.removeFromSuperview() }
            renderRestricted(into: aiLayer)
            return
        }

        ensureAILayout()
        updateAIHeader()

        let oldOffset = aiScroll.contentOffset
        aiContent.arrangedSubviews.forEach { $0.removeFromSuperview() }
        buildAIContent(into: aiContent)

        if case .plain(_) = coordinator.state {
            // 纯文本编辑区自己滚动：禁用外层 ScrollView，避免嵌套滚动互相抢手势
            aiScroll.isScrollEnabled = false
        } else {
            aiScroll.isScrollEnabled = true
        }

        aiLayer.layoutIfNeeded()
        aiScroll.layoutIfNeeded()
        if pendingScrollReset {
            aiScroll.setContentOffset(.zero, animated: false)
            pendingScrollReset = false
        } else if oldOffset.y > 0 {
            let maxY = max(0, aiScroll.contentSize.height - aiScroll.bounds.height)
            aiScroll.setContentOffset(CGPoint(x: 0, y: min(oldOffset.y, maxY)), animated: false)
        }
    }

    private func makeTranslateRow() -> UIView {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsHorizontalScrollIndicator = false
        let row = UIStackView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 6
        row.alignment = .center
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)
        ])

        let target = store.config.general.translateTarget
        let langButton = UIFactory.button(
            "译成 \(target) ▾",
            filled: false,
            color: .systemTeal,
            fontSize: 12,
            capsule: true,
            insets: NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        )
        langButton.addAction(UIAction { [weak self] _ in
            self?.showTranslateTargetPicker()
        }, for: .touchUpInside)
        row.addArrangedSubview(langButton)
        row.addArrangedSubview(UIFactory.label("只翻译输入框里的内容", size: 10, color: .tertiaryLabel, lines: 1))
        return scroll
    }

    private func showTranslateTargetPicker() {
        let current = store.config.general.translateTarget
        let sheet = UIAlertController(title: "翻译成", message: "源语言自动检测", preferredStyle: .actionSheet)
        for target in AppConfig.translateTargets {
            let title = (target == current ? "✓ " : "") + target
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                self.store.update { $0.general.translateTarget = target }
                self.renderAI()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = aiLayer
            pop.sourceRect = CGRect(x: 30, y: 16, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    private func buildAIContent(into content: UIStackView) {
        content.addArrangedSubview(makeSourceCard())

        switch coordinator.state {
        case .idle:
            if hasInput(for: aiTab) {
                let start = UIFactory.button(
                    "开始生成",
                    filled: true,
                    fontSize: 13,
                    capsule: true,
                    insets: NSDirectionalEdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)
                )
                start.addAction(UIAction { [weak self] _ in
                    self?.startGeneration(trigger: .tapChip)
                }, for: .touchUpInside)
                start.setContentHuggingPriority(.required, for: .horizontal)
                content.addArrangedSubview(UIFactory.hstack([start, UIView()], spacing: 0))
            }

        case .streaming(let insight, let replies, let progress):
            content.addArrangedSubview(makeProgressRow(progress))
            if aiTab == .reply, store.config.general.showInsight, let insight, !insight.isEmpty {
                content.addArrangedSubview(makeInsightView(insight))
            }
            for (index, text) in replies.enumerated() {
                let card = ReplyCardView(text: text, index: index, isStreaming: index == replies.count - 1)
                card.onTap = { [weak self] in self?.applyResult(text) }
                card.onLongPress = { [weak self] in self?.showCardMenu(text) }
                card.onSwipeLeft = { [weak self] in self?.startGeneration(trigger: .freshBatch) }
                content.addArrangedSubview(card)
            }
            let cancel = UIFactory.button(
                "取消生成",
                filled: false,
                color: .systemRed,
                fontSize: 12,
                capsule: true
            )
            cancel.addAction(UIAction { [weak self] _ in
                self?.coordinator.cancel(keepPartial: true)
            }, for: .touchUpInside)
            cancel.setContentHuggingPriority(.required, for: .horizontal)
            content.addArrangedSubview(UIFactory.hstack([UIView(), cancel], spacing: 0))

        case .done(let result):
            if aiTab == .reply, store.config.general.showInsight, let insight = result.insight, !insight.isEmpty {
                content.addArrangedSubview(makeInsightView(insight))
            }
            for (index, text) in result.replies.enumerated() {
                let card = ReplyCardView(text: text, index: index, isStreaming: false)
                card.onTap = { [weak self] in self?.applyResult(text) }
                card.onLongPress = { [weak self] in self?.showCardMenu(text) }
                card.onSwipeLeft = { [weak self] in self?.startGeneration(trigger: .freshBatch) }
                content.addArrangedSubview(card)
            }
            let fresh = UIFactory.button("换一批", filled: false, fontSize: 12, capsule: true)
            fresh.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .freshBatch)
            }, for: .touchUpInside)
            let keepTyping = UIFactory.button("继续打字", filled: false, color: .systemGray, fontSize: 12, capsule: true)
            keepTyping.addAction(UIAction { [weak self] _ in
                self?.exitAI(cancel: false)
            }, for: .touchUpInside)
            content.addArrangedSubview(UIFactory.hstack([fresh, UIView(), keepTyping], spacing: 6))
            let applyHint = aiTab == .reply ? "点卡片插入光标处" : "点卡片替换输入框内容"
            content.addArrangedSubview(UIFactory.label("\(applyHint) · 左滑换一批 · 长按更多", size: 10, color: .tertiaryLabel, lines: 1))

        case .plain(let text):
            content.addArrangedSubview(makePlainEditor(text))

        case .failed(let message, let canRetry, let showDiag):
            content.addArrangedSubview(makeFailureCard(message: message, canRetry: canRetry, showDiag: showDiag))
        }
    }

    /// 输入来源卡片：帮我回 = 最新剪贴板消息；帮我改 / 翻译 = 输入框里的全部内容（或选区）
    private func makeSourceCard() -> UIView {
        var title = ""
        var body = ""
        var placeholder = false
        var accent: UIColor = .secondaryLabel
        var bodyHeight: CGFloat = 88
        var footer: String?

        switch aiTab {
        case .reply:
            let latest = contextMessages.last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if latest.isEmpty {
                title = "帮我回 · 只处理复制的消息"
                body = "先在聊天里复制对方的消息（可多选或「选择到这里」，按换行拆成多条），再回来生成；输入框里打的字不作为回复对象。"
                placeholder = true
            } else {
                let extra = contextMessages.count > 1 ? " · 上下文 \(contextMessages.count - 1) 条" : ""
                title = "对方消息（来自剪贴板）\(extra)"
                body = latest
                accent = .systemIndigo
                bodyHeight = 92
                footer = "回复对象 = 最新一条；其余 \(max(0, contextMessages.count - 1)) 条作为对话上下文"
            }
        case .rewrite, .translate:
            let usesSelection = !selectedTextSnapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let source = usesSelection ? selectedTextSnapshot : draftSnapshot
            let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                title = aiTab == .rewrite ? "帮我改 · 只处理输入框内容" : "翻译 · 只处理输入框内容"
                body = aiTab == .rewrite
                    ? "先用键盘在输入框里打一段话（或选中一句），再点生成；剪贴板内容不参与。"
                    : "先用键盘在输入框里打要翻译的内容（或选中一句），再点生成；剪贴板内容不参与。"
                placeholder = true
            } else {
                title = usesSelection ? "待处理（选中 \(selectedTextSnapshot.count) 字）" : "待处理（输入框全部 \(draftSnapshot.count) 字）"
                body = source
                accent = aiTab == .translate ? .systemTeal : .systemBlue
                bodyHeight = 150
                footer = usesSelection
                    ? "已选中 \(selectedTextSnapshot.count) 字，将处理选区全部内容"
                    : "输入框共 \(draftSnapshot.count) 字，全部参与处理（不截断）"
            }
        }

        let titleLabel = UIFactory.label(title, size: 11, weight: .semibold, color: placeholder ? .secondaryLabel : accent, lines: 1)

        var headerItems: [UIView] = [titleLabel]
        if aiTab == .reply && !contextMessages.isEmpty {
            let clear = UIFactory.button(
                "清空",
                filled: false,
                color: .systemGray,
                fontSize: 10,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 3, leading: 7, bottom: 3, trailing: 7)
            )
            clear.addAction(UIAction { [weak self] _ in
                self?.clearContext()
            }, for: .touchUpInside)
            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            headerItems.append(spacer)
            headerItems.append(clear)
        }
        let header = UIFactory.hstack(headerItems, spacing: 4)

        var views: [UIView] = [header]
        if placeholder {
            let bodyLabel = UIFactory.label(body, size: 11, weight: .regular, color: .secondaryLabel, lines: 0)
            views.append(bodyLabel)
        } else {
            views.append(makeSourceTextView(body, height: bodyHeight))
        }
        if let footer, !footer.isEmpty {
            views.append(UIFactory.label(footer, size: 10, color: .tertiaryLabel, lines: 1))
        }
        let background: UIColor = placeholder ? .secondarySystemGroupedBackground : accent.withAlphaComponent(0.06)
        return UIFactory.card(views, spacing: 5, background: background)
    }

    /// 输入 / 选区展示区：固定较大高度 + 内部滚动，长文本也能看清全部内容
    private func makeSourceTextView(_ text: String, height: CGFloat) -> UITextView {
        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.text = text
        textView.font = .systemFont(ofSize: 13, weight: .regular)
        textView.textColor = Theme.keyLetterText
        textView.backgroundColor = Theme.panel
        textView.layer.cornerRadius = 10
        textView.layer.borderWidth = 1
        textView.layer.borderColor = Theme.panelBorder.cgColor
        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = true
        textView.textContainerInset = UIEdgeInsets(top: 7, left: 6, bottom: 7, right: 6)
        textView.heightAnchor.constraint(equalToConstant: height).isActive = true
        return textView
    }

    private func makeProgressRow(_ text: String) -> UIView {
        let spinner = UIFactory.spinner()
        let label = UIFactory.label(text, size: 12, weight: .medium, color: .secondaryLabel, lines: 1)
        let row = UIFactory.hstack([spinner, label], spacing: 8)
        return UIFactory.card([row], spacing: 0, background: UIColor.systemIndigo.withAlphaComponent(0.06))
    }

    private func makeInsightView(_ insight: AnalysisInsight) -> UIView {
        var views: [UIView] = []
        if insightExpanded {
            views.append(UIFactory.label("洞察", size: 11, weight: .semibold, color: .systemIndigo))
            if !insight.emotion.isEmpty {
                views.append(UIFactory.label("情绪：\(insight.emotion)", size: 13, weight: .regular))
            }
            if !insight.subtext.isEmpty {
                views.append(UIFactory.label("潜台词：\(insight.subtext)", size: 13, weight: .regular))
            }
            if !insight.advice.isEmpty {
                views.append(UIFactory.label("建议：\(insight.advice)", size: 13, weight: .regular))
            }
            views.append(UIFactory.label("点一下收起", size: 10, color: .tertiaryLabel))
        } else {
            let advice = insight.advice.isEmpty ? (insight.subtext.isEmpty ? "看看情绪再决定怎么回" : insight.subtext) : insight.advice
            let line = insight.emotion.isEmpty ? "建议：\(advice)" : "建议：\(advice) · 情绪：\(insight.emotion)"
            views.append(UIFactory.label(line, size: 13, weight: .medium, color: .label, lines: 1))
        }
        let card = UIFactory.card(views, spacing: 4, background: UIColor.systemIndigo.withAlphaComponent(0.06))
        card.isUserInteractionEnabled = true
        card.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(insightTapped)))
        return card
    }

    @objc private func insightTapped() {
        insightExpanded.toggle()
        renderAI()
    }

    private func makePlainEditor(_ text: String) -> UIView {
        let warning = UIFactory.label("模型未按格式返回，可修改后应用", size: 11, weight: .medium, color: .secondaryLabel)

        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.text = text
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = Theme.keyLetterText
        textView.backgroundColor = Theme.keyLetter
        textView.layer.cornerRadius = 10
        textView.layer.borderWidth = 1
        textView.layer.borderColor = Theme.panelBorder.cgColor
        textView.isEditable = true
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = true
        textView.textContainerInset = UIEdgeInsets(top: 7, left: 6, bottom: 7, right: 6)
        textView.heightAnchor.constraint(equalToConstant: 132).isActive = true
        plainTextView = textView

        let regen = UIFactory.button("重新生成", filled: false, fontSize: 12, capsule: true)
        regen.addAction(UIAction { [weak self] _ in
            self?.startGeneration(trigger: .freshBatch)
        }, for: .touchUpInside)
        let copy = UIFactory.button("复制", filled: false, color: .systemGray, fontSize: 12, capsule: true)
        copy.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            UIPasteboard.general.string = self.plainTextView?.text ?? text
        }, for: .touchUpInside)
        let apply = UIFactory.button(aiTab == .reply ? "插入" : "应用", filled: true, fontSize: 12, capsule: true)
        apply.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.applyResult(self.plainTextView?.text ?? text)
        }, for: .touchUpInside)

        return UIFactory.vstack([warning, textView, UIFactory.hstack([regen, copy, UIView(), apply], spacing: 6)], spacing: 6)
    }

    private func makeFailureCard(message: String, canRetry: Bool, showDiag: Bool) -> UIView {
        let messageLabel = UIFactory.label(message, size: 13, weight: .medium)
        let card = UIFactory.card([messageLabel], spacing: 4, background: UIColor.systemRed.withAlphaComponent(0.06))

        var items: [UIView] = []
        if canRetry {
            let retry = UIFactory.button("重试", filled: true, fontSize: 12, capsule: true)
            retry.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .retry)
            }, for: .touchUpInside)
            items.append(retry)
        }
        if showDiag {
            let copy = UIFactory.button("复制诊断", filled: false, color: .systemGray, fontSize: 12, capsule: true)
            copy.addAction(UIAction { [weak self] _ in
                self?.copyDiagnostic()
            }, for: .touchUpInside)
            items.append(copy)
        }
        if !canRetry && !showDiag {
            let fresh = UIFactory.button("换一批", filled: false, fontSize: 12, capsule: true)
            fresh.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .freshBatch)
            }, for: .touchUpInside)
            items.append(fresh)
        }
        let keepTyping = UIFactory.button("继续打字", filled: false, color: .systemGray, fontSize: 12, capsule: true)
        keepTyping.addAction(UIAction { [weak self] _ in
            self?.exitAI(cancel: false)
        }, for: .touchUpInside)
        items.append(UIView())
        items.append(keepTyping)

        return UIFactory.vstack([card, UIFactory.hstack(items, spacing: 6)], spacing: 6)
    }

    // MARK: - Restricted Mode (未开启允许完全访问：键盘可打字，AI 不可用)

    private func renderRestricted(into container: UIView) {
        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .fill

        let card = UIFactory.card([
            UIFactory.label("AI 功能暂不可用", size: 13, weight: .semibold),
            UIFactory.label(
                "当前键盘没有「允许完全访问」：九宫格 / 26 键拼音打字、中英切换、符号页都可以正常用，只是 AI 生成需要联网和读取 App Group 配置。\n请到 系统设置 → 通用 → 键盘 → AI 聊天键盘 打开「允许完全访问」；TrollStore 下若打开后仍提示，可到主 App「设置 → 键盘诊断」查看原因。",
                size: 12,
                color: .secondaryLabel,
                lines: 0
            )
        ], spacing: 6)

        let copyButton = UIFactory.button("复制诊断", filled: false, color: .systemGray, fontSize: 12, capsule: true)
        copyButton.addAction(UIAction { [weak self] _ in
            self?.copyDiagnostic()
        }, for: .touchUpInside)
        copyButton.setContentHuggingPriority(.required, for: .horizontal)

        let backButton = UIFactory.button("返回键盘", filled: true, fontSize: 12, capsule: true)
        backButton.addAction(UIAction { [weak self] _ in
            self?.exitAI(cancel: false)
        }, for: .touchUpInside)
        backButton.setContentHuggingPriority(.required, for: .horizontal)

        stack.addArrangedSubview(card)
        stack.addArrangedSubview(UIFactory.hstack([copyButton, UIView(), backButton], spacing: 6))

        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])
    }

    // MARK: - Writeback

    private func applyResult(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let replaceDraft = aiTab != .reply || !store.config.replySettings.insertReply
        guard writer.apply(trimmed, replaceDraft: replaceDraft, proxy: textDocumentProxy) != nil else {
            showToast("没有内容可写入", duration: 2)
            return
        }
        refreshDraft()
        layer = .base
        renderAll()
        showToast(replaceDraft ? "已替换" : "已插入", actionTitle: "撤销", action: { [weak self] in
            self?.undoLastApply()
        }, duration: 4)
    }

    private func undoLastApply() {
        guard writer.undo(proxy: textDocumentProxy) else { return }
        refreshDraft()
        if layer == .ai {
            renderAI()
        } else {
            renderAll()
        }
        showToast("已撤销", duration: 2)
    }

    // MARK: - Card Menu

    private func showCardMenu(_ text: String) {
        let alert = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "预览全文", style: .default) { [weak self] _ in
            self?.showFullText(text)
        })
        alert.addAction(UIAlertAction(title: "复制", style: .default) { _ in
            UIPasteboard.general.string = text
        })
        alert.addAction(UIAlertAction(title: "重新生成", style: .default) { [weak self] _ in
            self?.startGeneration(trigger: .freshBatch)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = alert.popoverPresentationController {
            pop.sourceView = aiLayer
            pop.sourceRect = CGRect(x: aiLayer.bounds.midX, y: aiLayer.bounds.maxY - 40, width: 1, height: 1)
        }
        present(alert, animated: true)
    }

    private func showFullText(_ text: String) {
        let alert = UIAlertController(title: "预览", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "复制", style: .default) { _ in
            UIPasteboard.general.string = text
        })
        alert.addAction(UIAlertAction(title: "关闭", style: .cancel))
        present(alert, animated: true)
    }

    // MARK: - Diagnostic

    /// 只在用户点「复制诊断」时生成，界面上不直接展示 host / key 尾号
    private func copyDiagnostic() {
        let model = store.config.defaultModel()
        let host = model.flatMap { URL(string: $0.baseURL)?.host ?? $0.baseURL } ?? "-"
        let tail = model.map { $0.apiKey.isEmpty ? "空" : String($0.apiKey.suffix(4)) } ?? "空"
        var container = "不可用"
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID) {
            container = FileManager.default.isWritableFile(atPath: dir.path) ? "可写" : "只读"
        }
        let line = "诊断：host=\(host) · 模型=\(model?.modelName ?? "-") · key尾=\(tail) · 系统完全访问=\(hasFullAccess) · 共享容器=\(container) · 受限模式=\(restrictedMode)"
        UIPasteboard.general.string = line
        showToast("诊断信息已复制", duration: 2)
    }

    // MARK: - Object / Persona Panel

    private func presentPersonaSheet() {
        guard personaSheet == nil else { return }
        hideToast()
        let sheet = PersonaSheetView()
        sheet.onChanged = { [weak self] in
            self?.refreshAfterObjectChange()
        }
        sheet.onClose = { [weak self] in
            self?.hidePersonaSheet(renderAfter: true)
        }
        sheet.onCreateObject = { [weak self] name in
            guard let self else { return }
            self.createObjectAndSelect(name: name)
            self.personaSheet?.rebuild()
            self.refreshAfterObjectChange()
        }
        personaSheet = sheet
        view.addSubview(sheet)
        NSLayoutConstraint.activate([
            sheet.topAnchor.constraint(equalTo: view.topAnchor),
            sheet.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sheet.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            sheet.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func hidePersonaSheet(renderAfter: Bool) {
        personaSheet?.removeFromSuperview()
        personaSheet = nil
        if renderAfter {
            refreshAfterObjectChange()
        }
    }

    private func createObjectAndSelect(name: String) {
        var newID: UUID?
        store.update { cfg in
            let object = ObjectProfile(
                name: name,
                relation: "朋友",
                intimacy: 0.6,
                note: "",
                personaID: cfg.replySettings.defaultPersonaID
            )
            newID = object.id
            cfg.objects.append(object)
        }
        if let newID {
            store.selectObject(newID)
        }
    }

    private func refreshAfterObjectChange() {
        renderTopBar()
        if layer == .ai {
            renderAI()
        } else {
            renderIME()
        }
    }

    // MARK: - Toast

    private func showToast(_ text: String, actionTitle: String? = nil, action: (() -> Void)? = nil, duration: TimeInterval = 2.5) {
        toastWorkItem?.cancel()
        toastStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        toastLabel.text = text
        toastStack.addArrangedSubview(toastLabel)

        if let actionTitle, let action {
            var cfg = UIButton.Configuration.plain()
            cfg.title = actionTitle
            cfg.baseForegroundColor = .systemYellow
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 2)
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: 12, weight: .bold)
                return out
            }
            let button = UIButton(configuration: cfg)
            button.addAction(UIAction { [weak self] _ in
                self?.hideToast()
                action()
            }, for: .touchUpInside)
            toastStack.addArrangedSubview(button)
        }

        toastContainer.isHidden = false
        let item = DispatchWorkItem { [weak self] in
            self?.hideToast()
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    private func hideToast() {
        toastWorkItem?.cancel()
        toastWorkItem = nil
        toastContainer.isHidden = true
    }
}
