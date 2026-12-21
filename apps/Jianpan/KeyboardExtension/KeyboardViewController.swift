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
    private var sourceCardExpanded: Bool = false
    private var sourceCardSignature: String = ""
    private var aiSourceHeightConstraint: NSLayoutConstraint!
    private var hasNewClipboard: Bool = false
    // 剪贴板读取挂起状态：iOS 16+ 键盘扩展首次读取会弹系统「允许粘贴」确认，
    // 确认前读取返回空；挂起后等确认完成自动重试，避免丢掉这次复制。
    private enum ClipboardPendingAction { case none, autoRead, manualPaste }
    private var pendingClipboardAction: ClipboardPendingAction = .none
    private static var savedPendingClipboardAction: ClipboardPendingAction = .none
    private var clipboardRetryWork: DispatchWorkItem?
    private var clipboardRetryCount: Int = 0
    private var clipboardAutoAnnounce: Bool = false
    private var clipboardRecheckWork: DispatchWorkItem?
    private var clipboardRecheckRemaining: Int = 0

    private var requestSucceeded = false
    private var effectiveFullAccess = true

    private var heightConstraint: NSLayoutConstraint!
    private var topBarHeightConstraint: NSLayoutConstraint!
    private var aiLayoutReady = false
    private var presetGridSignature = ""
    private var displayComposing = false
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

    // 顶部展示条（白底：打字态显示可点选的拼音音节，AI 态显示场景提示）
    private let displayLabel = UILabel()
    private let displayCursor = UIView()
    private let displayClearButton = UIButton(type: .system)
    private let topAIButton = UIButton(type: .system)
    private let syllableScroll = UIScrollView()
    private let syllableStack = UIStackView()
    private var syllableChipSignature = ""

    // AI 层持久化视图（参考 Lovekey：工具行 / 来源卡片 / 人设宫格 / 右侧动作列）
    private let aiToolbarHost = UIView()
    private let aiSourceHost = UIView()
    private let aiRightHost = UIStackView()
    private let aiScroll = UIScrollView()
    private let aiContent = UIStackView()
    private let aiResultsHost = UIStackView()
    private let aiPresetGrid = UIStackView()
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
        restorePendingClipboardIfNeeded()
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
        // 打字态不逐字读取全文（避免每敲一个字都移动光标），进入 AI 面板 / 生成前再读取
        if layer == .base { return }
        if !isReadingDraft {
            refreshDraft()
            if !coordinator.isStreaming { renderAI() }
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

        heightConstraint = view.heightAnchor.constraint(equalToConstant: 360)
        heightConstraint.priority = UILayoutPriority(999)
        heightConstraint.isActive = true

        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.axis = .vertical
        rootStack.spacing = 4
        rootStack.alignment = .fill
        view.addSubview(rootStack)

        // 顶部白色圆角展示条
        topBarHost.translatesAutoresizingMaskIntoConstraints = false
        topBarHost.backgroundColor = Theme.panel
        topBarHost.layer.cornerRadius = 14
        topBarHost.layer.borderWidth = 1
        topBarHost.layer.borderColor = Theme.panelBorder.cgColor
        topBarHost.layer.shadowColor = UIColor.black.cgColor
        topBarHost.layer.shadowOpacity = 0.06
        topBarHost.layer.shadowOffset = CGSize(width: 0, height: 1)
        topBarHost.layer.shadowRadius = 3
        topBarHost.isUserInteractionEnabled = true

        displayLabel.translatesAutoresizingMaskIntoConstraints = false
        displayLabel.numberOfLines = 1
        displayLabel.lineBreakMode = .byTruncatingTail
        displayLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        displayLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        displayLabel.isUserInteractionEnabled = true
        displayLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(displayBarTapped)))
        topBarHost.addSubview(displayLabel)

        displayCursor.translatesAutoresizingMaskIntoConstraints = false
        displayCursor.backgroundColor = Theme.accent
        displayCursor.layer.cornerRadius = 1
        displayCursor.setContentHuggingPriority(.required, for: .horizontal)
        displayCursor.setContentCompressionResistancePriority(.required, for: .horizontal)
        topBarHost.addSubview(displayCursor)

        var clearCfg = UIButton.Configuration.plain()
        clearCfg.image = UIImage(systemName: "xmark.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .regular))
        clearCfg.baseForegroundColor = UIColor.systemGray3
        clearCfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
        displayClearButton.configuration = clearCfg
        displayClearButton.translatesAutoresizingMaskIntoConstraints = false
        displayClearButton.addAction(UIAction { [weak self] _ in
            self?.displayClearTapped()
        }, for: .touchUpInside)
        topBarHost.addSubview(displayClearButton)

        // 打字面板右上角 AI 切换按钮（AI 面板时隐藏）
        var aiCfg = UIButton.Configuration.filled()
        aiCfg.title = "AI"
        aiCfg.baseBackgroundColor = Theme.accent
        aiCfg.baseForegroundColor = .white
        aiCfg.cornerStyle = .capsule
        aiCfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
        aiCfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 12.5, weight: .bold)
            out.foregroundColor = UIColor.white
            return out
        }
        topAIButton.configuration = aiCfg
        topAIButton.translatesAutoresizingMaskIntoConstraints = false
        topAIButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.openAI(tab: self.lastAITab)
        }, for: .touchUpInside)
        topBarHost.addSubview(topAIButton)

        // 顶栏可点选拼音音节条（9 键打字时替换纯文本显示）
        syllableScroll.translatesAutoresizingMaskIntoConstraints = false
        syllableScroll.showsHorizontalScrollIndicator = false
        syllableScroll.showsVerticalScrollIndicator = false
        syllableScroll.alwaysBounceHorizontal = false
        syllableScroll.isHidden = true
        topBarHost.addSubview(syllableScroll)

        syllableStack.translatesAutoresizingMaskIntoConstraints = false
        syllableStack.axis = .horizontal
        syllableStack.spacing = 0
        syllableStack.alignment = .center
        syllableScroll.addSubview(syllableStack)

        NSLayoutConstraint.activate([
            displayLabel.leadingAnchor.constraint(equalTo: topBarHost.leadingAnchor, constant: 14),
            displayLabel.centerYAnchor.constraint(equalTo: topBarHost.centerYAnchor),
            displayCursor.leadingAnchor.constraint(equalTo: displayLabel.trailingAnchor, constant: 2),
            displayCursor.centerYAnchor.constraint(equalTo: topBarHost.centerYAnchor),
            displayCursor.widthAnchor.constraint(equalToConstant: 2),
            displayCursor.heightAnchor.constraint(equalToConstant: 20),
            displayCursor.trailingAnchor.constraint(lessThanOrEqualTo: topAIButton.leadingAnchor, constant: -4),
            topAIButton.trailingAnchor.constraint(equalTo: displayClearButton.leadingAnchor, constant: -2),
            topAIButton.centerYAnchor.constraint(equalTo: topBarHost.centerYAnchor),
            topAIButton.heightAnchor.constraint(equalToConstant: 28),
            topAIButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 34),
            displayClearButton.trailingAnchor.constraint(equalTo: topBarHost.trailingAnchor, constant: -8),
            displayClearButton.centerYAnchor.constraint(equalTo: topBarHost.centerYAnchor),
            displayClearButton.widthAnchor.constraint(equalToConstant: 34),
            displayClearButton.heightAnchor.constraint(equalToConstant: 34),
            syllableScroll.leadingAnchor.constraint(equalTo: topBarHost.leadingAnchor, constant: 8),
            syllableScroll.trailingAnchor.constraint(equalTo: topAIButton.leadingAnchor, constant: -4),
            syllableScroll.topAnchor.constraint(equalTo: topBarHost.topAnchor, constant: 2),
            syllableScroll.bottomAnchor.constraint(equalTo: topBarHost.bottomAnchor, constant: -2),
            syllableStack.leadingAnchor.constraint(equalTo: syllableScroll.contentLayoutGuide.leadingAnchor),
            syllableStack.trailingAnchor.constraint(equalTo: syllableScroll.contentLayoutGuide.trailingAnchor),
            syllableStack.topAnchor.constraint(equalTo: syllableScroll.contentLayoutGuide.topAnchor),
            syllableStack.bottomAnchor.constraint(equalTo: syllableScroll.contentLayoutGuide.bottomAnchor),
            syllableStack.heightAnchor.constraint(equalTo: syllableScroll.frameLayoutGuide.heightAnchor)
        ])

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

        topBarHeightConstraint = topBarHost.heightAnchor.constraint(equalToConstant: 46)
        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            rootStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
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

    private let baseKeyboardHeight: CGFloat = 366
    private let aiKeyboardHeight: CGFloat = 386

    private func renderAll() {
        aiRenderWork?.cancel()
        aiRenderWork = nil
        lastAIStreamingRender = false
        if layer == .base {
            setHeight(baseKeyboardHeight)
            baseLayer.isHidden = false
            aiLayer.isHidden = true
        } else {
            setHeight(aiKeyboardHeight)
            baseLayer.isHidden = true
            aiLayer.isHidden = false
        }
        topBarHeightConstraint.constant = 46
        updateDisplayBar()
        if layer == .base {
            renderBase()
        } else {
            renderAI()
        }
    }

    // MARK: - Config Snapshots

    private var isReadingDraft = false

    private func refreshDraft() {
        guard !isReadingDraft else { return }
        isReadingDraft = true
        defer { isReadingDraft = false }
        let proxy = textDocumentProxy
        // 输入框与选区都按完整内容快照：部分宿主单次 documentContextBeforeInput 只有近处窗口，
        // 这里分段读取光标前全部文本，避免「帮我改 / 翻译」只处理末尾一小段。
        draftSnapshot = TextDocumentReader.fullTextBeforeCursor(proxy)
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
    /// - 帮我回：只处理复制的消息（整批消息按顺序带上序号全部交给模型，避免只读一条）
    /// - 帮我改 / 翻译：只处理输入框内容（选区优先，其次光标前草稿）
    private func buildInputs(tab: KeyboardTab) -> (input: String, context: [String]) {
        let draft = draftSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        let selection = selectedTextSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        switch tab {
        case .reply:
            let messages = contextMessages
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if messages.isEmpty { return ("", []) }
            // 复制的多条消息全部放进输入，带序号交给模型自行判断哪条最新
            let numbered = messages.enumerated()
                .map { "【消息\($0.offset + 1)】\n\($0.element)" }
                .joined(separator: "\n\n")
            return (numbered, [])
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
            refreshChrome()
        }
    }

    private func readClipboardIntoContext(announce: Bool = true) {
        clipboardAutoAnnounce = announce
        clipboardRetryWork?.cancel()
        clipboardRetryWork = nil
        clipboardRetryCount = 0

        if let raw = clipboard.readText(), !raw.isEmpty {
            clearPendingClipboard()
            applyClipboardText(raw, announce: announce)
            // 自动读取 / 首次授权读取可能只拿到第一条：延迟复查，拿到更完整内容时覆盖刷新
            if !announce || clipboard.lastReadMayBeIncomplete {
                scheduleClipboardRecheckIfNeeded()
            }
            return
        }
        // 有文本但读取为空：通常是复制后系统「允许粘贴」弹窗还没确认（键盘扩展首次读取会先返回空）。
        // 挂起并在弹窗确认后自动重试，不再丢掉这次复制。
        if UIPasteboard.general.hasStrings {
            pendingClipboardAction = .autoRead
            KeyboardViewController.savedPendingClipboardAction = .autoRead
            hasNewClipboard = true
            refreshChrome()
            scheduleClipboardRetry()
        } else {
            clearPendingClipboard()
            hasNewClipboard = false
            refreshChrome()
        }
    }

    private func applyClipboardText(_ raw: String, announce: Bool) {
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
        hasNewClipboard = false
        if layer == .base {
            // 参考 Lovekey：复制消息后自动进入 AI 面板，直接点人设生成
            openAI(tab: lastAITab)
        } else {
            refreshChrome()
            renderAI()
        }
        if announce {
            showToast("已读取剪贴板 \(parts.count) 条消息", duration: 1.5)
        }
    }

    /// 自动读取后的完整性复查：授权弹窗刚确认时首次可能只返回第一个 item，
    /// 延迟重读几次，读到更完整内容就替换上下文并刷新界面。
    private func scheduleClipboardRecheckIfNeeded() {
        clipboardRecheckWork?.cancel()
        clipboardRecheckWork = nil
        clipboardRecheckRemaining = 3
        scheduleClipboardRecheck()
    }

    private func scheduleClipboardRecheck() {
        guard clipboardRecheckRemaining > 0 else { return }
        clipboardRecheckRemaining -= 1
        let delay: TimeInterval = clipboardRecheckRemaining >= 2 ? 0.45 : 0.8
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard let raw = self.clipboard.readText(), !raw.isEmpty else {
                if self.clipboard.lastReadMayBeIncomplete || UIPasteboard.general.hasStrings {
                    self.scheduleClipboardRecheck()
                }
                return
            }
            let general = self.store.config.general
            let limit = max(1, general.maxContextItems)
            let parts = ClipboardSplitter.messages(from: raw, limit: limit)
            let currentText = self.contextMessages.joined(separator: "\n")
            let newText = parts.joined(separator: "\n")
            let fuller = parts.count > self.contextMessages.count || newText.count > currentText.count
            if fuller {
                self.applyClipboardText(raw, announce: false)
            }
            if self.clipboard.lastReadMayBeIncomplete {
                self.scheduleClipboardRecheck()
            }
        }
        clipboardRecheckWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelClipboardRecheck() {
        clipboardRecheckWork?.cancel()
        clipboardRecheckWork = nil
        clipboardRecheckRemaining = 0
    }

    /// 弹窗确认后（或键盘重新出现时）恢复挂起的剪贴板读取并立即重试
    private func restorePendingClipboardIfNeeded() {
        if pendingClipboardAction == .none, KeyboardViewController.savedPendingClipboardAction != .none {
            pendingClipboardAction = KeyboardViewController.savedPendingClipboardAction
        }
        guard pendingClipboardAction != .none else { return }
        clipboardRetryWork?.cancel()
        clipboardRetryWork = nil
        retryPendingClipboardRead()
    }

    private func scheduleClipboardRetry() {
        guard clipboardRetryCount < 6 else {
            // 多次仍读不到（用户可能点了不允许）：保持挂起状态，等再次点按钮/键盘重新出现时重试
            refreshChrome()
            return
        }
        clipboardRetryCount += 1
        clipboardRetryWork?.cancel()
        let delay: TimeInterval = clipboardRetryCount <= 2 ? 0.5 : 0.9
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pendingClipboardAction != .none else { return }
            self.retryPendingClipboardRead()
        }
        clipboardRetryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func retryPendingClipboardRead() {
        guard pendingClipboardAction != .none else { return }
        if let raw = clipboard.readText(), !raw.isEmpty {
            let action = pendingClipboardAction
            clearPendingClipboard()
            switch action {
            case .manualPaste:
                applyManualPasted(raw)
            case .autoRead:
                applyClipboardText(raw, announce: clipboardAutoAnnounce)
                scheduleClipboardRecheckIfNeeded()
            case .none:
                break
            }
            return
        }
        if UIPasteboard.general.hasStrings, clipboardRetryCount < 6 {
            scheduleClipboardRetry()
        } else {
            refreshChrome()
        }
    }

    private func clearPendingClipboard() {
        clipboardRetryWork?.cancel()
        clipboardRetryWork = nil
        clipboardRetryCount = 0
        pendingClipboardAction = .none
        KeyboardViewController.savedPendingClipboardAction = .none
    }

    private func clearContext() {
        cancelClipboardRecheck()
        contextMessages.removeAll()
        sourceCardExpanded = false
        sourceCardSignature = ""
        if layer == .ai {
            refreshChrome()
            renderAI()
        }
    }

    /// 手动粘贴：每次点击都把当前剪贴板内容追加进「帮我回」的来源消息，可连续多次粘贴
    private func pasteClipboardToContext() {
        clipboardAutoAnnounce = false
        clipboardRetryWork?.cancel()
        clipboardRetryWork = nil
        clipboardRetryCount = 0

        if let raw = clipboard.readText(), !raw.isEmpty {
            clearPendingClipboard()
            applyManualPasted(raw)
            return
        }
        if UIPasteboard.general.hasStrings {
            // 系统「允许粘贴」弹窗确认前读取为空：挂起，确认后自动完成粘贴
            pendingClipboardAction = .manualPaste
            KeyboardViewController.savedPendingClipboardAction = .manualPaste
            hasNewClipboard = true
            refreshChrome()
            showToast("请在系统弹窗点「允许粘贴」", duration: 1.8)
            scheduleClipboardRetry()
            return
        }
        showToast("剪贴板是空的", duration: 1.5)
    }

    private func applyManualPasted(_ raw: String) {
        cancelClipboardRecheck()
        let limit = max(1, store.config.general.maxContextItems)
        let parts = ClipboardSplitter.messages(from: raw, limit: limit)
        guard !parts.isEmpty else {
            showToast("剪贴板里没有可用文字", duration: 1.5)
            return
        }
        // 手动粘贴不因内容已存在而跳过（允许重复贴），并至少保留 20 条以支持连续多次粘贴
        contextMessages.append(contentsOf: parts)
        let cap = max(limit, 20)
        if contextMessages.count > cap {
            contextMessages.removeFirst(contextMessages.count - cap)
        }
        hasNewClipboard = false

        if aiTab != .reply {
            aiTab = .reply
            lastAITab = .reply
            insightExpanded = false
            coordinator.setTab(.reply)
            pendingScrollReset = true
        }
        if layer == .ai {
            refreshChrome()
            renderAI()
        } else {
            renderAll()
        }
        showToast("已粘贴 \(parts.count) 条消息（共 \(contextMessages.count) 条）", duration: 1.8)
    }

    // MARK: - Top Bar

    // MARK: - Top Display Bar & AI Chrome

    private func refreshChrome() {
        updateDisplayBar()
        if layer == .ai {
            renderAIToolbar()
            renderAISource()
        }
    }

    /// 顶部展示条：打字态（9 键）显示可点选的拼音音节；AI 态显示「粘贴对话后选择回复方式」等提示
    private func updateDisplayBar() {
        topAIButton.isHidden = (layer == .ai)
        if layer == .base {
            if ime.hasComposition {
                if ime.mode == .chinese9 {
                    let syllables = ime.displaySyllables
                    updateSyllableBar(syllables, show: !syllables.isEmpty)
                    displayLabel.isHidden = true
                    displayCursor.isHidden = true
                    displayComposing = true
                    return
                }
                let text = ime.compositionDisplay.isEmpty ? ime.composing : ime.compositionDisplay
                displayLabel.text = text
                displayLabel.font = .systemFont(ofSize: 18, weight: .semibold)
                displayLabel.textColor = Theme.keyLetterText
                displayLabel.lineBreakMode = .byTruncatingHead
                displayComposing = true
            } else {
                displayLabel.text = "输入拼音开始打字…"
                displayLabel.font = .systemFont(ofSize: 15, weight: .regular)
                displayLabel.textColor = Theme.mutedText
                displayLabel.lineBreakMode = .byTruncatingTail
                displayComposing = false
            }
        } else {
            let text: String
            switch aiTab {
            case .reply:
                if pendingClipboardAction != .none {
                    text = "请在弹窗点「允许粘贴」，将自动读取剪贴板"
                } else if contextMessages.isEmpty {
                    text = "👇 在键盘粘贴对话后，选择回复方式"
                } else {
                    text = "已读取 \(contextMessages.count) 条消息 · 点人设直接生成"
                }
            case .rewrite:
                let trimmed = draftSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
                text = trimmed.isEmpty ? "输入你想说的话，我们帮你优化" : draftSnapshot
            case .translate:
                let trimmed = draftSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
                text = trimmed.isEmpty ? "输入要翻译的内容，点人设直接生成" : draftSnapshot
            }
            displayLabel.text = text
            displayLabel.font = .systemFont(ofSize: 16, weight: .semibold)
            displayLabel.textColor = Theme.accent
            displayLabel.lineBreakMode = .byTruncatingTail
            displayComposing = false
        }
        updateSyllableBar([], show: false)
        displayLabel.isHidden = false
        displayCursor.isHidden = (displayLabel.text ?? "").isEmpty
    }

    /// 顶栏音节条：每个音节可单独点开选拼音（如 ni'hao → 点 hao 换成 gao）
    private func updateSyllableBar(_ syllables: [String], show: Bool) {
        syllableScroll.isHidden = !show
        guard show else {
            syllableChipSignature = ""
            return
        }
        let signature = syllables.joined(separator: "|")
        if signature == syllableChipSignature { return }
        syllableChipSignature = signature
        syllableStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, syllable) in syllables.enumerated() {
            if index > 0 {
                let sep = UILabel()
                sep.font = .systemFont(ofSize: 16, weight: .medium)
                sep.textColor = Theme.mutedText
                sep.text = "'"
                syllableStack.addArrangedSubview(sep)
            }
            var cfg = UIButton.Configuration.plain()
            cfg.title = syllable
            cfg.baseForegroundColor = Theme.accent
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 6, trailing: 4)
            cfg.titleLineBreakMode = .byClipping
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
                out.foregroundColor = Theme.accent
                return out
            }
            let button = UIButton(configuration: cfg)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.addAction(UIAction { [weak self] _ in
                self?.showSyllableAlternatives(at: index)
            }, for: .touchUpInside)
            syllableStack.addArrangedSubview(button)
        }
        syllableScroll.setContentOffset(.zero, animated: false)
    }

    /// 点顶栏某个音节：列出同数字编码的其它音节；也可继续打开整串切分
    private func showSyllableAlternatives(at index: Int) {
        guard ime.mode == .chinese9, ime.hasComposition else { return }
        let syllables = ime.displaySyllables
        guard syllables.indices.contains(index), !(syllables.count == 1 && syllables[0] == ime.composing) else {
            showPinyinPicker()
            return
        }
        let options = ime.syllableAlternatives(at: index)
        let current = syllables[index]
        let sheet = UIAlertController(
            title: "选择第 \(index + 1) 个拼音",
            message: syllables.joined(separator: "'"),
            preferredStyle: .actionSheet
        )
        for syllable in options.prefix(10) {
            let title = (syllable == current ? "✓ " : "") + syllable
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                guard let self else { return }
                self.ime.selectSyllable(at: index, as: syllable)
                self.refreshIME()
            })
        }
        sheet.addAction(UIAlertAction(title: "更多切分 / 选拼音…", style: .default) { [weak self] _ in
            DispatchQueue.main.async { self?.showPinyinPicker() }
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = view
            pop.sourceRect = CGRect(x: view.bounds.midX, y: 44, width: 1, height: 1)
        }
        present(sheet, animated: true)
    }

    @objc private func displayBarTapped() {
        if layer == .base {
            if ime.hasComposition {
                showPinyinPicker()
            } else {
                openAI(tab: lastAITab)
            }
        } else {
            if aiTab == .reply, contextMessages.isEmpty {
                readClipboardIntoContext()
            }
        }
    }

    private func displayClearTapped() {
        if layer == .base {
            if ime.hasComposition {
                ime.clearComposition()
                refreshIME()
                updateDisplayBar()
            }
        } else if aiTab == .reply {
            if !contextMessages.isEmpty {
                clearContext()
            } else {
                clearInputBox()
            }
        } else {
            clearInputBox()
        }
    }

    private func makeCircleIconButton(_ symbol: String, tint: UIColor = Theme.accent, action: @escaping () -> Void) -> UIButton {
        var cfg = UIButton.Configuration.filled()
        cfg.baseBackgroundColor = Theme.panel
        cfg.baseForegroundColor = tint
        cfg.cornerStyle = .capsule
        let symbolCfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        cfg.image = UIImage(systemName: symbol, withConfiguration: symbolCfg)
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        let button = UIButton(configuration: cfg)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.07
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 2
        button.widthAnchor.constraint(equalToConstant: 34).isActive = true
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func tabSymbol(_ tab: KeyboardTab) -> String {
        switch tab {
        case .reply: return "bubble.left.fill"
        case .rewrite: return "sparkles"
        case .translate: return "character.book.closed"
        }
    }

    /// AI 工具行（参考 Lovekey）：键盘按钮 + 当前任务胶囊 + 其他任务圆形图标 + 亲密度 + 下拉
    private func renderAIToolbar() {
        aiToolbarHost.subviews.forEach { $0.removeFromSuperview() }
        var items: [UIView] = []

        let keyboardButton = makeCircleIconButton("keyboard") { [weak self] in
            self?.exitAI(cancel: true)
        }
        items.append(keyboardButton)

        let allTabs = KeyboardTab.allCases
        let selectedIndex = allTabs.firstIndex(of: aiTab) ?? 0
        // 当前任务胶囊在最左，其余任务圆形图标跟在后面
        let ordered = [allTabs[selectedIndex]] + allTabs.filter { $0 != aiTab }
        for (index, tab) in ordered.enumerated() {
            if index == 0 {
                let pill = UIFactory.pill(
                    tab.title,
                    foreground: Theme.accent,
                    background: Theme.accentSoft,
                    fontSize: 12.5,
                    weight: .semibold,
                    insets: NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
                )
                // 胶囊里加图标：用 image + title
                var cfg = pill.configuration
                let symbolCfg = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
                cfg?.image = UIImage(systemName: tabSymbol(tab), withConfiguration: symbolCfg)
                cfg?.imagePadding = 4
                cfg?.baseForegroundColor = Theme.accent
                cfg?.baseBackgroundColor = Theme.accentSoft
                pill.configuration = cfg
                pill.layer.borderWidth = 1
                pill.layer.borderColor = Theme.accent.withAlphaComponent(0.55).cgColor
                pill.heightAnchor.constraint(equalToConstant: 34).isActive = true
                items.append(pill)
            } else {
                let circle = makeCircleIconButton(tabSymbol(tab), tint: Theme.mutedText) { [weak self] in
                    self?.aiTabChanged(index: allTabs.firstIndex(of: tab) ?? 0)
                }
                items.append(circle)
            }
        }

        if aiTab == .translate {
            let target = UIFactory.pill(
                "→ \(store.config.general.translateTarget)",
                foreground: .systemTeal,
                background: Theme.panel,
                fontSize: 11,
                weight: .semibold,
                insets: NSDirectionalEdgeInsets(top: 5, leading: 8, bottom: 5, trailing: 8)
            )
            target.addAction(UIAction { [weak self] _ in
                self?.showTranslateTargetPicker()
            }, for: .touchUpInside)
            target.setContentHuggingPriority(.required, for: .horizontal)
            target.setContentCompressionResistancePriority(.required, for: .horizontal)
            items.append(target)
        }

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        items.append(spacer)

        // 亲密度左侧：手动粘贴按钮（每次点击都追加当前剪贴板内容，支持多次粘贴）
        let paste = makeCircleIconButton("doc.on.clipboard", tint: Theme.accent) { [weak self] in
            self?.pasteClipboardToContext()
        }
        items.append(paste)

        let intimacy = Int((store.selectedObject.intimacy * 100).rounded())
        let heart = UIFactory.pill(
            "\(intimacy)%",
            foreground: Theme.mutedText,
            background: Theme.panel,
            fontSize: 11,
            weight: .semibold,
            insets: NSDirectionalEdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8)
        )
        heart.addAction(UIAction { [weak self] _ in
            self?.presentPersonaSheet()
        }, for: .touchUpInside)
        heart.setContentHuggingPriority(.required, for: .horizontal)
        heart.setContentCompressionResistancePriority(.required, for: .horizontal)
        items.append(heart)

        let chevron = makeCircleIconButton("chevron.down", tint: Theme.mutedText) { [weak self] in
            self?.presentPersonaSheet()
        }
        items.append(chevron)

        let row = UIFactory.hstack(items, spacing: 3)
        aiToolbarHost.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: aiToolbarHost.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: aiToolbarHost.trailingAnchor),
            row.topAnchor.constraint(equalTo: aiToolbarHost.topAnchor),
            row.bottomAnchor.constraint(equalTo: aiToolbarHost.bottomAnchor)
        ])
    }

    /// AI 来源卡片：帮我回 = 最新剪贴板消息；帮我改 / 翻译 = 输入框内容
    private func renderAISource() {
        var labelText = ""
        var labelFont: UIFont = .systemFont(ofSize: 18, weight: .semibold)
        var labelColor: UIColor = Theme.accent
        var fullText = ""
        var expandable = false

        switch aiTab {
        case .reply:
            let msgs = contextMessages
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if msgs.isEmpty {
                labelText = pendingClipboardAction != .none
                    ? "请在系统弹窗点「允许粘贴」，将自动读取刚才复制的内容"
                    : "粘贴对方消息后显示在这里"
                labelFont = .systemFont(ofSize: 15, weight: .medium)
                labelColor = Theme.mutedText
            } else {
                labelText = msgs.count > 1
                    ? "共\(msgs.count)条：\(msgs.joined(separator: " / "))"
                    : msgs[0]
                labelColor = Theme.accent
                fullText = msgs.joined(separator: "\n\n")
                expandable = true
            }
        case .rewrite, .translate:
            let usesSelection = !selectedTextSnapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let source = usesSelection ? selectedTextSnapshot : draftSnapshot
            let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                labelText = aiTab == .rewrite ? "在输入框打字后显示待改写内容" : "在输入框打字后显示待翻译内容"
                labelFont = .systemFont(ofSize: 15, weight: .medium)
                labelColor = Theme.mutedText
            } else {
                labelText = usesSelection ? "已选 \(selectedTextSnapshot.count) 字：\(source)" : source
                labelColor = aiTab == .translate ? .systemTeal : Theme.accent
                fullText = source
                expandable = true
            }
        }

        // 展开状态：在键盘内部变高并自带滚动，不弹系统窗口、不打断正在进行的生成
        let expandedNow = sourceCardExpanded && !fullText.isEmpty
        let targetHeight: CGFloat = expandedNow ? 126 : 58
        if let heightConstraint = aiSourceHeightConstraint, heightConstraint.constant != targetHeight {
            heightConstraint.constant = targetHeight
        }

        let signature = [
            aiTab.rawValue,
            expandedNow ? "1" : "0",
            expandable ? "1" : "0",
            labelText,
            fullText,
            "\(labelFont.pointSize)",
            "\(labelColor.description)"
        ].joined(separator: "|")
        if signature == sourceCardSignature { return }
        sourceCardSignature = signature
        sourceCardTapText = fullText
        aiSourceHost.subviews.forEach { $0.removeFromSuperview() }

        let card = UIView()
        card.translatesAutoresizingMaskIntoConstraints = false
        card.backgroundColor = Theme.panel
        card.layer.cornerRadius = 14
        card.layer.borderWidth = 1
        card.layer.borderColor = Theme.panelBorder.cgColor
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.05
        card.layer.shadowOffset = CGSize(width: 0, height: 1)
        card.layer.shadowRadius = 2
        card.isUserInteractionEnabled = true

        if expandedNow {
            let title = UILabel()
            title.translatesAutoresizingMaskIntoConstraints = false
            title.font = .systemFont(ofSize: 11, weight: .semibold)
            title.textColor = .secondaryLabel
            title.numberOfLines = 1
            if aiTab == .reply {
                let count = contextMessages.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
                title.text = count > 1 ? "已复制的消息（\(count) 条）" : "已复制的消息"
            } else {
                title.text = aiTab == .translate ? "待翻译内容（\(fullText.count) 字）" : "待改写内容（\(fullText.count) 字）"
            }

            var collapseCfg = UIButton.Configuration.plain()
            collapseCfg.title = "收起"
            collapseCfg.baseForegroundColor = Theme.accent
            collapseCfg.contentInsets = NSDirectionalEdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 2)
            collapseCfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
                out.foregroundColor = Theme.accent
                return out
            }
            let collapseButton = UIButton(configuration: collapseCfg)
            collapseButton.translatesAutoresizingMaskIntoConstraints = false
            collapseButton.addAction(UIAction { [weak self] _ in
                self?.setSourceCardExpanded(false)
            }, for: .touchUpInside)

            let textView = UITextView()
            textView.translatesAutoresizingMaskIntoConstraints = false
            textView.text = fullText
            textView.font = .systemFont(ofSize: 13, weight: .regular)
            textView.textColor = labelColor
            textView.backgroundColor = .clear
            textView.isEditable = false
            textView.isSelectable = true
            textView.isScrollEnabled = true
            textView.alwaysBounceVertical = true
            textView.showsVerticalScrollIndicator = true
            textView.textContainerInset = .zero
            textView.textContainer.lineFragmentPadding = 0

            card.addSubview(title)
            card.addSubview(collapseButton)
            card.addSubview(textView)
            NSLayoutConstraint.activate([
                title.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                title.topAnchor.constraint(equalTo: card.topAnchor, constant: 7),
                title.trailingAnchor.constraint(lessThanOrEqualTo: collapseButton.leadingAnchor, constant: -4),
                collapseButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
                collapseButton.centerYAnchor.constraint(equalTo: title.centerYAnchor),
                collapseButton.heightAnchor.constraint(equalToConstant: 22),
                textView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                textView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                textView.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
                textView.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -6)
            ])
        } else {
            let label = UILabel()
            label.translatesAutoresizingMaskIntoConstraints = false
            label.text = labelText
            label.font = labelFont
            label.textColor = labelColor
            label.numberOfLines = 2
            label.lineBreakMode = .byTruncatingTail
            card.addSubview(label)

            if expandable {
                let hint = UIImageView(image: UIImage(systemName: "chevron.down", withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)))
                hint.translatesAutoresizingMaskIntoConstraints = false
                hint.tintColor = Theme.mutedText
                hint.contentMode = .center
                card.addSubview(hint)
                NSLayoutConstraint.activate([
                    label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                    label.trailingAnchor.constraint(equalTo: hint.leadingAnchor, constant: -4),
                    label.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                    hint.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                    hint.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                    hint.widthAnchor.constraint(equalToConstant: 14),
                    hint.heightAnchor.constraint(equalToConstant: 18)
                ])
            } else {
                NSLayoutConstraint.activate([
                    label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                    label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
                    label.centerYAnchor.constraint(equalTo: card.centerYAnchor)
                ])
            }

            let tap = UITapGestureRecognizer(target: self, action: #selector(sourceCardTapped(_:)))
            card.addGestureRecognizer(tap)
        }

        aiSourceHost.addSubview(card)
        NSLayoutConstraint.activate([
            card.leadingAnchor.constraint(equalTo: aiSourceHost.leadingAnchor),
            card.trailingAnchor.constraint(equalTo: aiSourceHost.trailingAnchor),
            card.topAnchor.constraint(equalTo: aiSourceHost.topAnchor),
            card.bottomAnchor.constraint(equalTo: aiSourceHost.bottomAnchor)
        ])
    }

    private var sourceCardTapText: String = ""

    @objc private func sourceCardTapped(_ gesture: UITapGestureRecognizer) {
        if aiTab == .reply, contextMessages.isEmpty {
            readClipboardIntoContext()
            return
        }
        // 原地展开 / 收起来源内容（不弹系统弹窗，不取消正在进行的 AI 请求）
        guard !sourceCardTapText.isEmpty else { return }
        setSourceCardExpanded(!sourceCardExpanded)
    }

    private func setSourceCardExpanded(_ expanded: Bool) {
        guard sourceCardExpanded != expanded else { return }
        sourceCardExpanded = expanded
        renderAISource()
        aiLayer.layoutIfNeeded()
    }

    private func renderAIPresetGridIfNeeded() {
        let personas = store.config.personas.filter { $0.isEnabled }
        let activeID = currentPersona()?.id
        let signature = personas.map { "\($0.id.uuidString)|\($0.name)|\($0.emoji)" }.joined(separator: ";") + "#\(activeID?.uuidString ?? "")"
        if signature == presetGridSignature { return }
        presetGridSignature = signature

        aiPresetGrid.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard !personas.isEmpty else {
            aiPresetGrid.addArrangedSubview(UIFactory.label("还没有可用人设，请到主 App 添加", size: 12, color: .secondaryLabel, lines: 2))
            return
        }

        let columns = 3
        var index = 0
        while index < personas.count {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 6
            row.distribution = .fillEqually
            row.alignment = .fill
            for _ in 0..<columns {
                if index < personas.count {
                    let persona = personas[index]
                    let card = makePresetCard(persona, selected: persona.id == activeID)
                    row.addArrangedSubview(card)
                    index += 1
                } else {
                    let placeholder = UIView()
                    placeholder.translatesAutoresizingMaskIntoConstraints = false
                    row.addArrangedSubview(placeholder)
                }
            }
            row.heightAnchor.constraint(equalToConstant: 46).isActive = true
            aiPresetGrid.addArrangedSubview(row)
        }
    }

    private func makePresetCard(_ persona: Persona, selected: Bool) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        var cfg = UIButton.Configuration.filled()
        cfg.baseBackgroundColor = selected ? Theme.accent : Theme.panel
        cfg.baseForegroundColor = selected ? .white : Theme.keyLetterText
        cfg.cornerStyle = .fixed
        cfg.background.cornerRadius = 14
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 6, bottom: 4, trailing: 6)
        cfg.titleLineBreakMode = .byTruncatingTail
        let title = "\(persona.emoji) \(persona.name)"
        cfg.title = title
        let color: UIColor = selected ? .white : Theme.keyLetterText
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 14.5, weight: .semibold)
            out.foregroundColor = color
            return out
        }
        button.configuration = cfg
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = selected ? 0.16 : 0.06
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 2
        button.addAction(UIAction { [weak self] _ in
            self?.handlePresetTap(persona)
        }, for: .touchUpInside)
        return button
    }

    private func handlePresetTap(_ persona: Persona) {
        selectPersona(persona)
        refreshDraft()
        startGeneration(trigger: .tapChip, personaOverride: persona)
    }

    private func selectPersona(_ persona: Persona) {
        let objectID = store.selectedObject.id
        store.update { cfg in
            cfg.replySettings.defaultPersonaID = persona.id
            if let index = cfg.objects.firstIndex(where: { $0.id == objectID }) {
                cfg.objects[index].personaID = persona.id
            }
        }
        presetGridSignature = ""
        refreshChrome()
        if layer == .ai {
            renderAI()
        }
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

        case .openAI:
            openAI(tab: lastAITab)

        case .selectFirstSyllable(let syllable):
            ime.setFirstSyllable(syllable)
            refreshIME()
            updateDisplayBar()

        case .resetComposition:
            ime.clearComposition()
            refreshIME()
            updateDisplayBar()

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
        updateDisplayBar()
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

    /// 清空输入框内容：先移动到末尾，再把光标前全部文本删除（上限 4000 字，避免极端长文本卡主线程）
    private func clearInputBox() {
        ime.clearComposition()
        let proxy = textDocumentProxy
        isReadingDraft = true
        if let selected = proxy.selectedText, !selected.isEmpty {
            proxy.deleteBackward()
        }
        TextDocumentReader.moveCursorToEnd(proxy)
        let full = TextDocumentReader.fullTextBeforeCursor(proxy)
        let total = min(4000, full.count)
        var deleted = 0
        while deleted < total {
            proxy.deleteBackward()
            deleted += 1
        }
        isReadingDraft = false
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
        let sheet = UIAlertController(title: "选拼音 / 分词", message: "当前输入 \(ime.compositionDisplay)", preferredStyle: .actionSheet)
        let allTitle = (ime.pinyinFilter == nil ? "✓ " : "") + "自动切分"
        sheet.addAction(UIAlertAction(title: allTitle, style: .default) { [weak self] _ in
            guard let self else { return }
            self.ime.setPinyinFilter(nil)
            self.refreshIME()
        })
        // 当前正在用的切分放到最前面，方便直接点到
        var ordered = options
        let currentSeg = ime.selectedSegmentation?.joined(separator: "'")
            ?? ime.displaySyllables.joined(separator: "'")
        if !currentSeg.isEmpty, currentSeg != ime.composing, !ordered.contains(currentSeg) {
            ordered.insert(currentSeg, at: 0)
        }
        for option in ordered {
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
        sourceCardExpanded = false
        sourceCardSignature = ""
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
        sourceCardExpanded = false
        sourceCardSignature = ""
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

    private func startGeneration(trigger: Trigger, personaOverride: Persona? = nil, kind: AIRequestKind = .reply) {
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
            refreshChrome()
            return
        }
        let persona: Persona
        if let override = personaOverride {
            persona = override
        } else if let current = currentPersona() {
            persona = current
        } else if kind == .analyze {
            // 读懂TA 不依赖人设，仅用于找到可用模型
            persona = Persona(name: "分析助手", role: "", personaDescription: "", exampleMessage: "")
        } else {
            showToast("还没有可用人设，请到主 App 添加", duration: 2.5)
            return
        }
        guard let model = store.config.model(for: persona) ?? store.config.defaultModel() else {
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
            kind: kind,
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
            refreshChrome()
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
        guard !aiLayoutReady || aiScroll.superview !== aiLayer else { return }
        aiLayoutReady = true
        aiLayer.subviews.forEach { $0.removeFromSuperview() }
        aiContent.removeFromSuperview()
        aiResultsHost.removeFromSuperview()
        aiPresetGrid.removeFromSuperview()

        aiToolbarHost.translatesAutoresizingMaskIntoConstraints = false
        aiToolbarHost.backgroundColor = .clear
        aiLayer.addSubview(aiToolbarHost)

        aiSourceHost.translatesAutoresizingMaskIntoConstraints = false
        aiSourceHost.backgroundColor = .clear
        aiLayer.addSubview(aiSourceHost)

        aiRightHost.translatesAutoresizingMaskIntoConstraints = false
        aiRightHost.axis = .vertical
        aiRightHost.spacing = 5
        aiRightHost.distribution = .fillEqually
        aiRightHost.alignment = .fill
        aiLayer.addSubview(aiRightHost)
        buildAIRightColumn()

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

        aiResultsHost.translatesAutoresizingMaskIntoConstraints = false
        aiResultsHost.axis = .vertical
        aiResultsHost.spacing = 6
        aiResultsHost.alignment = .fill

        aiPresetGrid.translatesAutoresizingMaskIntoConstraints = false
        aiPresetGrid.axis = .vertical
        aiPresetGrid.spacing = 6
        aiPresetGrid.alignment = .fill

        aiContent.addArrangedSubview(aiResultsHost)
        aiContent.addArrangedSubview(aiPresetGrid)

        aiSourceHeightConstraint = aiSourceHost.heightAnchor.constraint(equalToConstant: 58)
        sourceCardSignature = ""

        NSLayoutConstraint.activate([
            aiSourceHeightConstraint,
            aiToolbarHost.topAnchor.constraint(equalTo: aiLayer.topAnchor),
            aiToolbarHost.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            aiToolbarHost.trailingAnchor.constraint(equalTo: aiLayer.trailingAnchor),
            aiToolbarHost.heightAnchor.constraint(equalToConstant: 40),

            aiSourceHost.topAnchor.constraint(equalTo: aiToolbarHost.bottomAnchor, constant: 4),
            aiSourceHost.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            aiSourceHost.trailingAnchor.constraint(equalTo: aiRightHost.leadingAnchor, constant: -6),

            aiRightHost.topAnchor.constraint(equalTo: aiToolbarHost.bottomAnchor, constant: 4),
            aiRightHost.trailingAnchor.constraint(equalTo: aiLayer.trailingAnchor),
            aiRightHost.bottomAnchor.constraint(equalTo: aiLayer.bottomAnchor),
            aiRightHost.widthAnchor.constraint(equalToConstant: 60),

            aiScroll.topAnchor.constraint(equalTo: aiSourceHost.bottomAnchor, constant: 4),
            aiScroll.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            aiScroll.trailingAnchor.constraint(equalTo: aiRightHost.leadingAnchor, constant: -6),
            aiScroll.bottomAnchor.constraint(equalTo: aiLayer.bottomAnchor),

            aiContent.topAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.topAnchor, constant: 2),
            aiContent.bottomAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.bottomAnchor, constant: -4),
            aiContent.leadingAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.leadingAnchor),
            aiContent.trailingAnchor.constraint(equalTo: aiScroll.contentLayoutGuide.trailingAnchor),
            aiContent.widthAnchor.constraint(equalTo: aiScroll.frameLayoutGuide.widthAnchor)
        ])
    }

    private func buildAIRightColumn() {
        aiRightHost.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // 读懂TA：蓝色主按钮（与来源卡片同高）
        var insightCfg = UIButton.Configuration.filled()
        insightCfg.baseBackgroundColor = Theme.accent
        insightCfg.baseForegroundColor = .white
        insightCfg.cornerStyle = .fixed
        insightCfg.background.cornerRadius = 14
        insightCfg.title = "读懂TA"
        insightCfg.image = UIImage(systemName: "sparkles", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold))
        insightCfg.imagePlacement = .top
        insightCfg.imagePadding = 2
        insightCfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 4, bottom: 6, trailing: 4)
        insightCfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 10.5, weight: .semibold)
            return out
        }
        let insightButton = UIButton(configuration: insightCfg)
        insightButton.layer.shadowColor = UIColor.black.cgColor
        insightButton.layer.shadowOpacity = 0.16
        insightButton.layer.shadowOffset = CGSize(width: 0, height: 1.5)
        insightButton.layer.shadowRadius = 3
        insightButton.addAction(UIAction { [weak self] _ in
            // 读懂TA：走独立分析请求（不套用人设，不生成回复话术）
            self?.startGeneration(trigger: .tapChip, kind: .analyze)
        }, for: .touchUpInside)
        aiRightHost.addArrangedSubview(insightButton)

        aiRightHost.addArrangedSubview(makeAIKeyButton(title: nil, symbol: "delete.left", fontSize: 18) { [weak self] in
            guard let self else { return }
            self.textDocumentProxy.deleteBackward()
            self.refreshDraft()
            self.renderAI()
        })
        aiRightHost.addArrangedSubview(makeAIKeyButton(title: "清空", symbol: nil, fontSize: 15) { [weak self] in
            self?.clearInputBox()
        })
        aiRightHost.addArrangedSubview(makeAIKeyButton(title: "发送", symbol: nil, fontSize: 16, bold: true) { [weak self] in
            guard let self else { return }
            self.handleIME(.enter)
            self.refreshDraft()
            self.renderAI()
        })
    }

    private func makeAIKeyButton(title: String?, symbol: String?, fontSize: CGFloat, bold: Bool = false, action: @escaping () -> Void) -> UIButton {
        var cfg = UIButton.Configuration.filled()
        cfg.baseBackgroundColor = Theme.keyFunction
        cfg.baseForegroundColor = Theme.keyFunctionText
        cfg.cornerStyle = .fixed
        cfg.background.cornerRadius = 14
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4)
        if let title {
            cfg.title = title
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: fontSize, weight: bold ? .bold : .medium)
                return out
            }
        }
        if let symbol {
            cfg.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: fontSize + 2, weight: .medium))
        }
        let button = UIButton(configuration: cfg)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.08
        button.layer.shadowOffset = CGSize(width: 0, height: 1)
        button.layer.shadowRadius = 2
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    private func renderAI() {
        plainTextView = nil

        if restrictedMode {
            aiLayoutReady = false
            aiLayer.subviews.forEach { $0.removeFromSuperview() }
            renderRestricted(into: aiLayer)
            return
        }

        ensureAILayout()
        updateDisplayBar()
        renderAIToolbar()
        renderAISource()

        let oldOffset = aiScroll.contentOffset
        updateAIResultsHost()
        renderAIPresetGridIfNeeded()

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

    private func updateAIResultsHost() {
        aiResultsHost.arrangedSubviews.forEach { $0.removeFromSuperview() }

        switch coordinator.state {
        case .idle:
            let persona = currentPersona()
            let title = "\(persona?.emoji ?? "💬") 当前人设：\(persona?.name ?? "未选") · 点下方人设直接生成"
            aiResultsHost.addArrangedSubview(UIFactory.label(title, size: 11, weight: .medium, color: .secondaryLabel, lines: 1))

        case .streaming(let insight, let replies, let progress):
            aiResultsHost.addArrangedSubview(makeProgressRow(progress))
            if coordinator.kind == .analyze {
                if let insight, !insight.isEmpty {
                    aiResultsHost.addArrangedSubview(makeAnalysisView(insight, streaming: true))
                }
                let cancel = UIFactory.button(
                    "取消分析",
                    filled: false,
                    color: .systemRed,
                    fontSize: 12,
                    capsule: true
                )
                cancel.addAction(UIAction { [weak self] _ in
                    self?.coordinator.cancel(keepPartial: true)
                }, for: .touchUpInside)
                cancel.setContentHuggingPriority(.required, for: .horizontal)
                aiResultsHost.addArrangedSubview(UIFactory.hstack([cancel, UIView()], spacing: 0))
                return
            }
            if aiTab == .reply, store.config.general.showInsight, let insight, !insight.isEmpty {
                aiResultsHost.addArrangedSubview(makeInsightView(insight))
            }
            for (index, text) in replies.enumerated() {
                let card = ReplyCardView(text: text, index: index, isStreaming: index == replies.count - 1)
                card.onTap = { [weak self] in self?.applyResult(text) }
                card.onLongPress = { [weak self] in self?.showCardMenu(text) }
                card.onSwipeLeft = { [weak self] in self?.startGeneration(trigger: .freshBatch) }
                aiResultsHost.addArrangedSubview(card)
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
            aiResultsHost.addArrangedSubview(UIFactory.hstack([cancel, UIView()], spacing: 0))

        case .done(let result):
            if coordinator.kind == .analyze {
                if let insight = result.insight, !insight.isEmpty {
                    aiResultsHost.addArrangedSubview(makeAnalysisView(insight, streaming: false))
                }
                let again = UIFactory.button("重新分析", filled: false, fontSize: 12, capsule: true)
                again.addAction(UIAction { [weak self] _ in
                    self?.startGeneration(trigger: .freshBatch, kind: .analyze)
                }, for: .touchUpInside)
                let copy = UIFactory.button("复制分析", filled: false, color: .systemGray, fontSize: 12, capsule: true)
                copy.addAction(UIAction { [weak self] _ in
                    guard let self, let insight = result.insight else { return }
                    UIPasteboard.general.string = self.analysisPlainText(insight)
                    self.showToast("分析内容已复制", duration: 1.5)
                }, for: .touchUpInside)
                let keepTyping = UIFactory.button("继续打字", filled: false, color: .systemGray, fontSize: 12, capsule: true)
                keepTyping.addAction(UIAction { [weak self] _ in
                    self?.exitAI(cancel: false)
                }, for: .touchUpInside)
                aiResultsHost.addArrangedSubview(UIFactory.hstack([again, copy, UIView(), keepTyping], spacing: 6))
                aiResultsHost.addArrangedSubview(UIFactory.label("分析只帮你理解对方，具体怎么回由你自己决定；也可以点下方人设生成回复参考", size: 10, color: .tertiaryLabel, lines: 2))
                return
            }
            if aiTab == .reply, store.config.general.showInsight, let insight = result.insight, !insight.isEmpty {
                aiResultsHost.addArrangedSubview(makeInsightView(insight))
            }
            for (index, text) in result.replies.enumerated() {
                let card = ReplyCardView(text: text, index: index, isStreaming: false)
                card.onTap = { [weak self] in self?.applyResult(text) }
                card.onLongPress = { [weak self] in self?.showCardMenu(text) }
                card.onSwipeLeft = { [weak self] in self?.startGeneration(trigger: .freshBatch) }
                aiResultsHost.addArrangedSubview(card)
            }
            let fresh = UIFactory.button("换一批", filled: false, fontSize: 12, capsule: true)
            fresh.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .freshBatch)
            }, for: .touchUpInside)
            let keepTyping = UIFactory.button("继续打字", filled: false, color: .systemGray, fontSize: 12, capsule: true)
            keepTyping.addAction(UIAction { [weak self] _ in
                self?.exitAI(cancel: false)
            }, for: .touchUpInside)
            aiResultsHost.addArrangedSubview(UIFactory.hstack([fresh, UIView(), keepTyping], spacing: 6))
            let applyHint = aiTab == .reply ? "点卡片插入光标处 · 长按更多" : "点卡片替换输入框内容 · 左滑换一批"
            aiResultsHost.addArrangedSubview(UIFactory.label(applyHint, size: 10, color: .tertiaryLabel, lines: 1))

        case .plain(let text):
            if coordinator.kind == .analyze {
                aiResultsHost.addArrangedSubview(makePlainAnalysisView(text))
            } else {
                aiResultsHost.addArrangedSubview(makePlainEditor(text))
            }

        case .failed(let message, let canRetry, let showDiag):
            aiResultsHost.addArrangedSubview(makeFailureCard(message: message, canRetry: canRetry, showDiag: showDiag, kind: coordinator.kind))
        }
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

    // MARK: - 读懂TA 分析卡

    private func makeAnalysisView(_ insight: AnalysisInsight, streaming: Bool) -> UIView {
        var views: [UIView] = []
        let title = UIFactory.label(streaming ? "读懂TA · 分析中…" : "读懂TA · 这句话的意思", size: 12, weight: .bold, color: .systemIndigo, lines: 1)
        if !insight.emotion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let pill = UIFactory.label("情绪：\(insight.emotion)", size: 11, weight: .semibold, color: .systemIndigo, lines: 1)
            views.append(UIFactory.hstack([title, UIView(), pill], spacing: 6))
        } else {
            views.append(title)
        }

        let meaning = insight.resolvedMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        if !meaning.isEmpty {
            views.append(makeAnalysisSection("潜在含义", meaning))
        }
        let psychology = insight.psychology.trimmingCharacters(in: .whitespacesAndNewlines)
        if !psychology.isEmpty {
            views.append(makeAnalysisSection("对方心理", psychology))
        }
        let wants = insight.wants.trimmingCharacters(in: .whitespacesAndNewlines)
        if !wants.isEmpty {
            views.append(makeAnalysisSection("对方想要", wants))
        }
        let advice = insight.advice.trimmingCharacters(in: .whitespacesAndNewlines)
        if !advice.isEmpty {
            views.append(makeAnalysisSection("回复参考", advice))
        }
        if views.count == 1 {
            views.append(UIFactory.label(streaming ? "正在分析对方的潜在含义与心理…" : "分析内容为空，可重新分析", size: 12, color: .secondaryLabel, lines: 2))
        }
        return UIFactory.card(views, spacing: 7, background: UIColor.systemIndigo.withAlphaComponent(0.07))
    }

    private func makeAnalysisSection(_ title: String, _ body: String) -> UIView {
        let head = UIFactory.label(title, size: 11, weight: .semibold, color: .systemIndigo, lines: 1)
        let text = UIFactory.label(body, size: 13, weight: .regular, color: .label, lines: 0)
        return UIFactory.vstack([head, text], spacing: 2)
    }

    private func analysisPlainText(_ insight: AnalysisInsight) -> String {
        var lines: [String] = []
        func trim(_ v: String) -> String { v.trimmingCharacters(in: .whitespacesAndNewlines) }
        if !trim(insight.emotion).isEmpty { lines.append("对方情绪：\(trim(insight.emotion))") }
        let meaning = trim(insight.resolvedMeaning)
        if !meaning.isEmpty { lines.append("潜在含义：\(meaning)") }
        let psychology = trim(insight.psychology)
        if !psychology.isEmpty { lines.append("对方心理：\(psychology)") }
        let wants = trim(insight.wants)
        if !wants.isEmpty { lines.append("对方想要：\(wants)") }
        let advice = trim(insight.advice)
        if !advice.isEmpty { lines.append("回复参考：\(advice)") }
        return lines.joined(separator: "\n")
    }

    /// 读懂TA 模型没按 JSON 返回时：只读展示原文，不提供「应用到输入框」
    private func makePlainAnalysisView(_ text: String) -> UIView {
        let title = UIFactory.label("读懂TA · 原始分析", size: 12, weight: .bold, color: .systemIndigo, lines: 1)
        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.text = text
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = .label
        textView.backgroundColor = .clear
        textView.isEditable = false
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = true
        textView.textContainerInset = UIEdgeInsets(top: 2, left: 0, bottom: 2, right: 0)
        textView.heightAnchor.constraint(equalToConstant: 140).isActive = true

        let again = UIFactory.button("重新分析", filled: false, fontSize: 12, capsule: true)
        again.addAction(UIAction { [weak self] _ in
            self?.startGeneration(trigger: .freshBatch, kind: .analyze)
        }, for: .touchUpInside)
        let copy = UIFactory.button("复制", filled: false, color: .systemGray, fontSize: 12, capsule: true)
        copy.addAction(UIAction { [weak self] _ in
            UIPasteboard.general.string = text
            self?.showToast("分析内容已复制", duration: 1.5)
        }, for: .touchUpInside)
        let card = UIFactory.card([title, textView], spacing: 4, background: UIColor.systemIndigo.withAlphaComponent(0.07))
        return UIFactory.vstack([card, UIFactory.hstack([again, copy, UIView()], spacing: 6)], spacing: 6)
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
        textView.heightAnchor.constraint(equalToConstant: 148).isActive = true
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

    private func makeFailureCard(message: String, canRetry: Bool, showDiag: Bool, kind: AIRequestKind = .reply) -> UIView {
        let messageLabel = UIFactory.label(message, size: 13, weight: .medium)
        let card = UIFactory.card([messageLabel], spacing: 4, background: UIColor.systemRed.withAlphaComponent(0.06))

        var items: [UIView] = []
        if canRetry {
            let retry = UIFactory.button("重试", filled: true, fontSize: 12, capsule: true)
            retry.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .retry, kind: kind)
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
            let fresh = UIFactory.button(kind == .analyze ? "重新分析" : "换一批", filled: false, fontSize: 12, capsule: true)
            fresh.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .freshBatch, kind: kind)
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
        isReadingDraft = true
        let writeback = writer.apply(trimmed, replaceDraft: replaceDraft, proxy: textDocumentProxy)
        isReadingDraft = false
        guard writeback != nil else {
            showToast("没有内容可写入", duration: 2)
            return
        }
        refreshDraft()
        // 应用结果后留在 AI 面板继续看候选 / 换一批，不再自动跳回打字面板
        if layer == .ai {
            renderAI()
            refreshChrome()
        } else {
            renderAll()
        }
        showToast(replaceDraft ? "已替换" : "已插入", actionTitle: "撤销", action: { [weak self] in
            self?.undoLastApply()
        }, duration: 4)
    }

    private func undoLastApply() {
        isReadingDraft = true
        let undone = writer.undo(proxy: textDocumentProxy)
        isReadingDraft = false
        guard undone else { return }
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
        refreshChrome()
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
