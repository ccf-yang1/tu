import UIKit

final class KeyboardViewController: UIInputViewController {

    // MARK: - State

    private enum ViewState {
        case idle
        case loading
        case results([String])
        case plain(String)
        case preview(String, Int)
        case error(String, Bool)
    }

    private let store = ConfigStore.shared

    private var currentTab: KeyboardTab = .reply
    private var selectedPersonaID: UUID?
    private var relationship: String = "朋友"
    private var intimacy: Double = 0.6
    private var lengthValue: Double = 0.5
    private var toneValue: Double = 0.45
    private var emojiValue: Double = 0.25
    private var translateTarget: String = "English"

    private var contextMessages: [String] = []
    private var lastClipboardText: String?
    private var draftSnapshot: String = ""
    private var lastMode: ModeConfig?
    private var lastOriginalText: String = ""
    private var lastResults: [String] = []
    private var responseCache: [String: ParsedResponse] = [:]

    private var undoOriginalText: String?
    private var undoAppliedText: String?
    private var undoWasInsert: Bool = false

    private var requestTask: Task<Void, Never>?
    private var state: ViewState = .idle
    private var plainTextView: UITextView?
    private var modeButtons: [UIButton] = []

    // Persona panel temp state
    private var panelPersonaID: UUID?
    private var panelRelationship: String = "朋友"
    private var panelIntimacy: Double = 0.6
    private var panelLength: Double = 0.5
    private var panelTone: Double = 0.45
    private var panelEmoji: Double = 0.25

    // MARK: - Views

    private let rootStack = UIStackView()
    private let topBar = UIStackView()
    private let ctxLabel = UILabel()
    private let refreshButton = UIButton(type: .system)
    private let closeButton = UIButton(type: .system)

    private let tabRow = UIStackView()
    private let tabControl = UISegmentedControl(items: KeyboardTab.allCases.map { $0.title })
    private let personaButton = UIButton(type: .system)

    private let modeScroll = UIScrollView()
    private let modeStack = UIStackView()

    private let contentScroll = UIScrollView()
    private let contentStack = UIStackView()

    private let footerBar = UIStackView()
    private let globeButton = UIButton(type: .system)
    private let hintLabel = UILabel()
    private let clearInputButton = UIButton(type: .system)
    private let undoButton = UIButton(type: .system)
    private let collapseButton = UIButton(type: .system)

    private let personaOverlay = UIView()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshFullAccess()
        setupUI()
        syncFromConfig()
        refreshDraft()
        renderModeButtons()
        render()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        store.reload()
        reportStatus()
        syncFromConfig()
        refreshDraft()
        autoReadClipboardIfNeeded()
        renderModeButtons()
        render()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let before = effectiveFullAccess
        refreshFullAccess()
        // hasFullAccess 有时要等视图真正出现后才变 true，状态变化时重绘
        if before != effectiveFullAccess {
            render()
        }
    }

    /// 是否真的被系统放行：有完全访问（TCC 授权）或能写 App Group 容器（无完全访问时容器只读）。
    /// 两者都不满足才进入受限模式（展示主 App 工作台生成的结果）。
    private var effectiveFullAccess = true
    private var requestSucceeded = false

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

    private func reportStatus() {
        refreshFullAccess()
    }

    private var restrictedMode: Bool { !effectiveFullAccess }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        requestTask?.cancel()
        requestTask = nil
        if case .loading = state {
            state = .idle
        }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        refreshDraft()
        updateControlsOnly()
    }

    // MARK: - Setup

    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground

        rootStack.axis = .vertical
        rootStack.spacing = 6
        rootStack.alignment = .fill
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(rootStack)

        let preferredHeight = view.heightAnchor.constraint(equalToConstant: 380)
        preferredHeight.priority = .defaultHigh
        preferredHeight.isActive = true

        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            rootStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            rootStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            rootStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10)
        ])

        // Top bar
        ctxLabel.font = .systemFont(ofSize: 12, weight: .medium)
        ctxLabel.textColor = .secondaryLabel
        ctxLabel.numberOfLines = 1
        ctxLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureIconButton(refreshButton, title: "↻")
        configureIconButton(closeButton, title: "×")
        refreshButton.addAction(UIAction { [weak self] _ in
            self?.refreshTapped()
        }, for: .touchUpInside)
        closeButton.addAction(UIAction { [weak self] _ in
            self?.dismissKeyboard()
        }, for: .touchUpInside)

        topBar.axis = .horizontal
        topBar.spacing = 6
        topBar.alignment = .center
        topBar.addArrangedSubview(ctxLabel)
        topBar.addArrangedSubview(refreshButton)
        topBar.addArrangedSubview(closeButton)

        // Tabs + persona
        tabControl.selectedSegmentIndex = 0
        tabControl.addAction(UIAction { [weak self] _ in
            self?.tabChanged()
        }, for: .valueChanged)
        tabControl.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tabControl.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureSmallButton(personaButton, title: "人设 · 高情商 ›", filled: false)
        personaButton.addAction(UIAction { [weak self] _ in
            self?.showPersonaPanel()
        }, for: .touchUpInside)

        tabRow.axis = .horizontal
        tabRow.spacing = 6
        tabRow.alignment = .center
        tabRow.addArrangedSubview(tabControl)
        tabRow.addArrangedSubview(personaButton)

        // Modes
        modeScroll.showsHorizontalScrollIndicator = false
        modeScroll.translatesAutoresizingMaskIntoConstraints = false
        modeStack.axis = .horizontal
        modeStack.spacing = 6
        modeStack.alignment = .center
        modeStack.translatesAutoresizingMaskIntoConstraints = false
        modeScroll.addSubview(modeStack)
        NSLayoutConstraint.activate([
            modeStack.leadingAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.leadingAnchor),
            modeStack.trailingAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.trailingAnchor),
            modeStack.topAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.topAnchor),
            modeStack.bottomAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.bottomAnchor),
            modeStack.heightAnchor.constraint(equalTo: modeScroll.frameLayoutGuide.heightAnchor),
            modeScroll.heightAnchor.constraint(equalToConstant: 36)
        ])

        // Content
        contentScroll.showsVerticalScrollIndicator = false
        contentScroll.translatesAutoresizingMaskIntoConstraints = false
        contentScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        contentScroll.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        contentStack.axis = .vertical
        contentStack.spacing = 6
        contentStack.alignment = .fill
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentScroll.addSubview(contentStack)
        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: contentScroll.contentLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: contentScroll.contentLayoutGuide.trailingAnchor),
            contentStack.topAnchor.constraint(equalTo: contentScroll.contentLayoutGuide.topAnchor),
            contentStack.bottomAnchor.constraint(equalTo: contentScroll.contentLayoutGuide.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: contentScroll.frameLayoutGuide.widthAnchor),
            contentScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 110)
        ])

        // Footer
        globeButton.setTitle("◎", for: .normal)
        globeButton.titleLabel?.font = .systemFont(ofSize: 18)
        globeButton.addAction(UIAction { [weak self] _ in
            self?.advanceToNextInputMode()
        }, for: .touchUpInside)
        globeButton.setContentHuggingPriority(.required, for: .horizontal)

        hintLabel.font = .systemFont(ofSize: 10, weight: .regular)
        hintLabel.textColor = .tertiaryLabel
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 1
        hintLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        hintLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        configureSmallButton(clearInputButton, title: "清空输入", filled: false, destructive: true)
        clearInputButton.addAction(UIAction { [weak self] _ in
            self?.clearInputTapped()
        }, for: .touchUpInside)
        clearInputButton.setContentHuggingPriority(.required, for: .horizontal)
        clearInputButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        configureSmallButton(undoButton, title: "撤销替换", filled: false)
        undoButton.isHidden = true
        undoButton.addAction(UIAction { [weak self] _ in
            self?.undoLastApply()
        }, for: .touchUpInside)

        configureSmallButton(collapseButton, title: "收起", filled: false)
        collapseButton.addAction(UIAction { [weak self] _ in
            self?.dismissKeyboard()
        }, for: .touchUpInside)

        footerBar.axis = .horizontal
        footerBar.spacing = 6
        footerBar.alignment = .center
        footerBar.addArrangedSubview(globeButton)
        footerBar.addArrangedSubview(hintLabel)
        footerBar.addArrangedSubview(clearInputButton)
        footerBar.addArrangedSubview(undoButton)
        footerBar.addArrangedSubview(collapseButton)

        rootStack.addArrangedSubview(topBar)
        rootStack.addArrangedSubview(tabRow)
        rootStack.addArrangedSubview(modeScroll)
        rootStack.addArrangedSubview(contentScroll)
        rootStack.addArrangedSubview(footerBar)

        // Persona overlay
        personaOverlay.backgroundColor = .systemGroupedBackground
        personaOverlay.translatesAutoresizingMaskIntoConstraints = false
        personaOverlay.isHidden = true
        view.addSubview(personaOverlay)
        NSLayoutConstraint.activate([
            personaOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            personaOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            personaOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            personaOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func configureIconButton(_ button: UIButton, title: String) {
        var cfg = UIButton.Configuration.tinted()
        cfg.title = title
        cfg.cornerStyle = .medium
        cfg.baseBackgroundColor = .systemGray4
        cfg.baseForegroundColor = .label
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 7, bottom: 5, trailing: 7)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
            return out
        }
        button.configuration = cfg
    }

    private func configureSmallButton(_ button: UIButton, title: String, filled: Bool, destructive: Bool = false) {
        var cfg = filled ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        cfg.title = title
        cfg.cornerStyle = .medium
        let color: UIColor = destructive ? .systemRed : .systemIndigo
        cfg.baseBackgroundColor = color
        cfg.baseForegroundColor = filled ? .white : color
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 9, bottom: 6, trailing: 9)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
            return out
        }
        button.configuration = cfg
    }

    // MARK: - Config

    private func syncFromConfig() {
        let cfg = store.config
        selectedPersonaID = cfg.replySettings.defaultPersonaID ?? cfg.personas.first?.id
        relationship = cfg.replySettings.relationship
        intimacy = cfg.replySettings.intimacy
        lengthValue = cfg.replySettings.length
        toneValue = cfg.replySettings.tone
        emojiValue = cfg.replySettings.emojiCount
    }

    private func loadConfigIfNeeded() {
        if selectedPersonaID == nil {
            syncFromConfig()
        }
    }

    private var translateDirectionText: String {
        translateTarget == "English" ? "中文 → English" : "English → 中文"
    }

    private var translateSourceLanguage: String {
        translateTarget == "English" ? "中文" : "English"
    }

    private var shouldInsertReply: Bool {
        currentTab == .reply && store.config.replySettings.insertReply
    }

    private func currentPersona() -> Persona? {
        if let id = selectedPersonaID, let p = store.config.personas.first(where: { $0.id == id }) {
            return p
        }
        return store.config.persona(id: nil)
    }

    private func refreshDraft() {
        let draft = textDocumentProxy.documentContextBeforeInput ?? ""
        let maxChars = max(100, store.config.general.maxInputChars)
        if draft.count > maxChars {
            draftSnapshot = String(draft.suffix(maxChars))
        } else {
            draftSnapshot = draft
        }
    }

    private func autoReadClipboardIfNeeded() {
        guard store.config.general.autoReadClipboard else { return }
        readClipboard(force: false)
    }

    private func readClipboard(force: Bool) {
        guard let raw = UIPasteboard.general.string else { return }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if !force && text == lastClipboardText { return }
        lastClipboardText = text
        appendContext(text)
    }

    private func appendContext(_ text: String) {
        let general = store.config.general
        if !general.keepContext {
            contextMessages = [text]
            return
        }
        if !contextMessages.contains(text) {
            contextMessages.append(text)
        }
        let limit = max(1, general.maxContextItems)
        if contextMessages.count > limit {
            contextMessages.removeFirst(contextMessages.count - limit)
        }
    }

    // MARK: - Controls

    private func updateControlsOnly() {
        let idx = KeyboardTab.allCases.firstIndex(of: currentTab) ?? 0
        if tabControl.selectedSegmentIndex != idx {
            tabControl.selectedSegmentIndex = idx
        }
        let personaName = currentPersona()?.name ?? "未选择"
        personaButton.configuration?.title = "人设 · \(personaName) ›"

        switch currentTab {
        case .reply:
            ctxLabel.text = contextMessages.isEmpty ? "帮我回 · 剪贴板为空" : "帮我回 · 上下文 \(contextMessages.count) 条"
        case .rewrite:
            ctxLabel.text = "输入框草稿 · \(draftSnapshot.count) 字"
        case .translate:
            ctxLabel.text = "翻译 · \(translateDirectionText)"
        }

        if undoAppliedText == nil {
            undoButton.isHidden = true
        } else {
            undoButton.isHidden = false
            undoButton.configuration?.title = undoWasInsert ? "撤销插入" : "撤销替换"
        }

        let hasInput = !(textDocumentProxy.documentContextBeforeInput ?? "").isEmpty
        clearInputButton.isEnabled = hasInput
    }

    private func updateControlsOnlyAndRender() {
        updateControlsOnly()
        render()
    }

    private func renderModeButtons() {
        modeStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        modeButtons = []
        let modes = store.config.enabledModes()
        guard !modes.isEmpty else {
            let label = makeLabel("请在设置中至少启用一个模式", size: 12, color: .secondaryLabel)
            modeStack.addArrangedSubview(label)
            return
        }
        let visible = Array(modes.prefix(4))
        for mode in visible {
            let button = UIButton(type: .system)
            let selected = (lastMode?.id == mode.id)
            applyModeButtonStyle(button, title: mode.name, color: uiColor(hex: mode.colorHex), selected: selected)
            button.addAction(UIAction { [weak self] _ in
                self?.generate(mode: mode)
            }, for: .touchUpInside)
            modeButtons.append(button)
            modeStack.addArrangedSubview(button)
        }
        if modes.count > 4 {
            let more = UIButton(type: .system)
            configureSmallButton(more, title: "更多", filled: false)
            let extra = Array(modes.dropFirst(4))
            more.addAction(UIAction { [weak self] _ in
                self?.presentModeMenu(extra)
            }, for: .touchUpInside)
            modeButtons.append(more)
            modeStack.addArrangedSubview(more)
        }
    }

    private func applyModeButtonStyle(_ button: UIButton, title: String, color: UIColor, selected: Bool) {
        var cfg = selected ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
        cfg.title = title
        cfg.cornerStyle = .medium
        cfg.baseBackgroundColor = color
        cfg.baseForegroundColor = selected ? .white : color
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 9, bottom: 7, trailing: 9)
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
            return out
        }
        button.configuration = cfg
    }

    private func presentModeMenu(_ modes: [ModeConfig]) {
        let alert = UIAlertController(title: "更多模式", message: nil, preferredStyle: .actionSheet)
        for mode in modes {
            alert.addAction(UIAlertAction(title: mode.name, style: .default) { [weak self] _ in
                self?.generate(mode: mode)
            })
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func tabChanged() {
        requestTask?.cancel()
        let index = max(0, min(tabControl.selectedSegmentIndex, KeyboardTab.allCases.count - 1))
        currentTab = KeyboardTab.allCases[index]
        lastMode = nil
        state = .idle
        refreshDraft()
        if currentTab == .reply {
            autoReadClipboardIfNeeded()
        }
        renderModeButtons()
        render()
    }

    private func refreshTapped() {
        refreshDraft()
        autoReadClipboardIfNeeded()
        state = .idle
        render()
    }

    // MARK: - Generation

    private func generate(mode: ModeConfig) {
        refreshDraft()
        // 帮我回：每次点击都重新检查剪贴板，优先回复剪贴板里刚复制的内容，而不是输入框草稿
        if currentTab == .reply {
            readClipboard(force: false)
        }
        if restrictedMode {
            lastMode = mode
            state = .idle
            renderModeButtons()
            render()
            return
        }
        let cfg = store.config
        guard let model = cfg.model(for: mode) else {
            state = .error("还没有配置模型，请到主 App 设置里配置 API", false)
            render()
            return
        }
        let base = model.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = model.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = model.modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty || key.isEmpty || modelName.isEmpty {
            state = .error("API 配置不完整：请检查 Base URL、API Key 和模型名", false)
            render()
            return
        }

        let input: String
        let context: [String]
        switch currentTab {
        case .reply:
            // 有剪贴板/上下文时，回复对象只取最新一条剪贴板内容；输入框草稿不参与，
            // 避免「复制了新消息，却按输入框里的旧句子来回复」。
            if let latest = contextMessages.last, !latest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                input = latest
                context = contextMessages
            } else {
                input = draftSnapshot
                context = []
            }
            if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                state = .error("没有可回复的内容：先在微信复制对方消息，或在输入框写点草稿", false)
                render()
                return
            }
        case .rewrite:
            input = draftSnapshot
            context = contextMessages
            if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                state = .error("输入框为空，先用系统键盘打一段草稿再点模式按钮", false)
                render()
                return
            }
        case .translate:
            input = draftSnapshot
            context = []
            if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                state = .error("输入框为空，先打一段要翻译的草稿", false)
                render()
                return
            }
        }

        guard let persona = currentPersona() else {
            state = .error("没有可用人设，请到设置里添加人设", false)
            render()
            return
        }

        let messages = PromptBuilder.buildMessages(
            tab: currentTab,
            config: cfg,
            persona: persona,
            mode: mode,
            input: input,
            contextMessages: context,
            sourceLanguage: translateSourceLanguage,
            targetLanguage: translateTarget
        )

        lastMode = mode
        lastOriginalText = input
        lastResults = []
        requestTask?.cancel()

        let cacheKey = [
            currentTab.rawValue,
            mode.id.uuidString,
            mode.prompt,
            persona.id.uuidString,
            store.config.replySettings.relationship,
            String(format: "%.2f", store.config.replySettings.intimacy),
            String(format: "%.2f", store.config.replySettings.length),
            String(format: "%.2f", store.config.replySettings.tone),
            String(format: "%.2f", store.config.replySettings.emojiCount),
            String(store.config.replySettings.resultCount),
            translateTarget,
            input,
            context.joined(separator: "\u{1F}")
        ].joined(separator: "|")
        if let cached = responseCache[cacheKey] {
            switch cached {
            case .list(let items):
                lastResults = items
                state = .results(items)
            case .plain(let text):
                state = cfg.promptTemplates.allowNonJSONEditable ? .plain(text) : .error("模型未按 JSON 返回，已拒绝结果；可在设置里开启非 JSON 可编辑兜底", false)
            }
            renderModeButtons()
            render()
            return
        }

        state = .loading
        renderModeButtons()
        render()

        let timeout = cfg.general.timeoutSeconds
        let filter = cfg.promptTemplates.filterReasoning
        let expectedCount = cfg.replySettings.resultCount

        requestTask = Task { [weak self] in
            guard let self else { return }
            do {
                let raw = try await APIClient.chat(
                    model: model,
                    messages: messages,
                    timeout: timeout,
                    filterReasoning: filter
                )
                let parsed = try ResponseParser.parse(
                    content: raw,
                    expectedCount: expectedCount,
                    filterThinking: filter
                )
                DispatchQueue.main.async {
                    self.requestSucceeded = true
                    if self.responseCache.count >= 20 {
                        self.responseCache.removeAll()
                    }
                    self.responseCache[cacheKey] = parsed
                    switch parsed {
                    case .list(let items):
                        self.lastResults = items
                        self.state = .results(items)
                    case .plain(let text):
                        if cfg.promptTemplates.allowNonJSONEditable {
                            self.state = .plain(text)
                        } else {
                            self.state = .error("模型未按 JSON 返回，已拒绝结果；可在设置里开启非 JSON 可编辑兜底", false)
                        }
                    }
                    self.renderModeButtons()
                    self.render()
                }
            } catch is CancellationError {
            } catch let err as APIError {
                if case .cancelled = err { return }
                DispatchQueue.main.async {
                    if case .network(let detail) = err, !self.requestSucceeded {
                        let diag = self.diagnosticLine(for: model)
                        self.state = .error("联网失败（\(detail)）。\n\(diag)\n如持续失败：检查网络连接，或在 设置 → 通用 → 键盘 → AI 聊天键盘 确认“允许完全访问”已开启。", true)
                    } else {
                        self.state = .error(err.errorDescription ?? "请求失败", err.canRetry)
                    }
                    self.renderModeButtons()
                    self.render()
                }
            } catch {
                DispatchQueue.main.async {
                    self.state = .error(error.localizedDescription, true)
                    self.renderModeButtons()
                    self.render()
                }
            }
        }
    }

    /// 受限模式下展示主 App 工作台写入的结果，点击插入到输入框
    private func renderSharedResults() {
        guard let payload = SharedResults.load() else {
            let title = makeLabel("先在主 App 生成", size: 12, weight: .semibold)
            let body = makeLabel("当前环境下键盘无法直接联网。请打开「AI 聊天键盘」App，在「工作台」输入内容并生成，结果会自动出现在这里，点一下即可插入。", size: 11, color: .secondaryLabel)
            let card = makeCard([title, body], spacing: 4)
            card.backgroundColor = UIColor.systemIndigo.withAlphaComponent(0.08)
            contentStack.addArrangedSubview(card)
            return
        }

        let header = makeRow(
            left: makeLabel("主 App 生成 · \(payload.tabTitle) · \(relativeTimeText(payload.timestamp))", size: 11, weight: .semibold, color: .systemIndigo),
            right: makeLabel("\(payload.items.count) 条", size: 10, color: .tertiaryLabel)
        )
        contentStack.addArrangedSubview(header)

        for item in payload.items {
            let text = makeLabel(item, size: 13, weight: .medium)
            let insert = makeSmallButton("插入", filled: true)
            insert.addAction(UIAction { [weak self] _ in
                self?.applyText(item, insert: true)
            }, for: .touchUpInside)
            contentStack.addArrangedSubview(makeCard([makeRow(left: text, right: insert)], spacing: 4))
        }

        let hint = makeLabel("结果来自主 App 的「工作台」，在那里修改内容后可重新生成。", size: 10, color: .tertiaryLabel)
        let clear = makeSmallButton("清空所有回答", filled: false, destructive: true)
        clear.addAction(UIAction { [weak self] _ in
            SharedResults.clear()
            self?.render()
        }, for: .touchUpInside)
        let footerRow = UIStackView(arrangedSubviews: [hint, clear])
        footerRow.axis = .horizontal
        footerRow.spacing = 6
        footerRow.alignment = .center
        contentStack.addArrangedSubview(footerRow)
    }

    private func relativeTimeText(_ timestamp: Double) -> String {
        let diff = max(0, Date().timeIntervalSince1970 - timestamp)
        if diff < 60 { return "刚刚" }
        if diff < 3600 { return "\(Int(diff / 60)) 分钟前" }
        if diff < 86400 { return "\(Int(diff / 3600)) 小时前" }
        return "\(Int(diff / 86400)) 天前"
    }

    /// 出错时给用户/开发者看的现场信息，便于区分「配置没读到」还是「系统没放行网络」
    private func diagnosticLine(for model: APIModel) -> String {
        let host = URL(string: model.baseURL)?.host ?? model.baseURL
        let tail = model.apiKey.isEmpty ? "空" : String(model.apiKey.suffix(4))
        var container = "不可用"
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID) {
            container = FileManager.default.isWritableFile(atPath: dir.path) ? "可写" : "只读"
        }
        return "诊断：host=\(host) · 模型=\(model.modelName) · key尾=\(tail) · 系统完全访问=\(hasFullAccess) · 共享容器=\(container)"
    }

    private func cancelRequest() {
        requestTask?.cancel()
        requestTask = nil
        state = .idle
        render()
    }

    // MARK: - Render

    private func render() {
        updateControlsOnly()
        let isLoading: Bool
        if case .loading = state { isLoading = true } else { isLoading = false }
        modeButtons.forEach { $0.isEnabled = !isLoading }

        contentStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        plainTextView = nil

        if restrictedMode {
            renderSharedResults()
            return
        }

        switch state {
        case .idle:
            renderIdle()
        case .loading:
            renderLoading()
        case .results(let items):
            renderResults(items)
        case .plain(let text):
            renderPlainFallback(text)
        case .preview(let text, let index):
            renderPreview(text, index: index)
        case .error(let message, let retryable):
            renderError(message, retryable: retryable)
        }
    }

    private func renderIdle() {
        switch currentTab {
        case .reply:
            let latest = lastClipboardText ?? "剪贴板为空：先在微信复制对方消息"
            let title = lastClipboardText == nil ? "剪贴板" : "已自动读取剪贴板最近一条"
            let preview = makeLabel(latest, size: 12)
            let readMore = makeSmallButton("再读一条", filled: false)
            readMore.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.readClipboard(force: true)
                self.render()
            }, for: .touchUpInside)
            let topRow = makeRow(left: makeLabel(title, size: 12, weight: .semibold), right: readMore)
            contentStack.addArrangedSubview(makeCard([topRow, preview], spacing: 6))
            contentStack.addArrangedSubview(makeContextCard())
            let hint = makeLabel("选好人设后，点击上方任一模式按钮即自动生成 \(store.config.replySettings.resultCount) 条回复。", size: 11, color: .secondaryLabel)
            let hintCard = makeCard([hint], spacing: 4)
            hintCard.backgroundColor = UIColor.systemIndigo.withAlphaComponent(0.08)
            contentStack.addArrangedSubview(hintCard)

        case .rewrite:
            let draftText = draftSnapshot.isEmpty ? "输入框为空：先用系统键盘打一段草稿" : "“\(draftSnapshot)”"
            let card = makeCard([
                makeLabel("已识别输入框草稿", size: 12, weight: .semibold),
                makeLabel(draftText, size: 12, color: .secondaryLabel),
                makeLabel("点上方任一模式，结合当前人设（\(currentPersona()?.name ?? "未选择")）生成 \(store.config.replySettings.resultCount) 条改写。", size: 11, color: .secondaryLabel)
            ], spacing: 5)
            contentStack.addArrangedSubview(card)

        case .translate:
            let dirLabel = makeLabel(translateDirectionText, size: 13, weight: .semibold)
            let swap = makeSmallButton("切换方向", filled: false)
            swap.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.translateTarget = (self.translateTarget == "English") ? "中文" : "English"
                self.render()
            }, for: .touchUpInside)
            let row = makeRow(left: dirLabel, right: swap)
            let card = makeCard([
                row,
                makeLabel("点上方任一模式按钮，把输入框草稿翻译并改写为 \(store.config.replySettings.resultCount) 条结果。", size: 11, color: .secondaryLabel)
            ], spacing: 6)
            contentStack.addArrangedSubview(card)
        }
    }

    private func makeContextCard() -> UIView {
        let title = makeLabel("已选上下文（\(contextMessages.count) 条）", size: 12, weight: .semibold)
        let manage = makeSmallButton("管理 / 清空", filled: false)
        manage.addAction(UIAction { [weak self] _ in
            self?.showContextMenu()
        }, for: .touchUpInside)
        var views: [UIView] = [makeRow(left: title, right: manage)]
        if contextMessages.isEmpty {
            views.append(makeLabel("还没有上下文；复制微信消息会自动追加。", size: 11, color: .secondaryLabel))
        } else {
            for item in contextMessages {
                views.append(makeLabel("· \(item)", size: 11, color: .secondaryLabel))
            }
        }
        return makeCard(views, spacing: 4)
    }

    private func showContextMenu() {
        let alert = UIAlertController(title: "对话上下文", message: "仅当前键盘会话内存中保留，关闭键盘或切 App 自动清空。", preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "从剪贴板追加", style: .default) { [weak self] _ in
            guard let self else { return }
            self.readClipboard(force: true)
            self.render()
        })
        alert.addAction(UIAlertAction(title: "清空上下文", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.contextMessages.removeAll()
            self.lastClipboardText = nil
            self.render()
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        present(alert, animated: true)
    }

    private func renderLoading() {
        let spinner = UIActivityIndicatorView(style: .medium)
        spinner.startAnimating()
        let label = makeLabel("生成中… 点“×”或下方按钮可取消", size: 12, color: .secondaryLabel)
        let cancel = makeSmallButton("取消", filled: false)
        cancel.addAction(UIAction { [weak self] _ in
            self?.cancelRequest()
        }, for: .touchUpInside)
        let row = UIStackView(arrangedSubviews: [spinner, label])
        row.axis = .horizontal
        row.spacing = 8
        row.alignment = .center
        contentStack.addArrangedSubview(makeCard([row, cancel], spacing: 8))
    }

    private func renderResults(_ items: [String]) {
        let isReply = shouldInsertReply
        for (index, text) in items.enumerated() {
            let tag = makeLabel("方案 \(index + 1)", size: 12, weight: .semibold, color: .systemIndigo)
            let preview = makeSmallButton("预览", filled: false)
            preview.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.state = .preview(text, index)
                self.render()
            }, for: .touchUpInside)
            let apply = makeSmallButton(isReply ? "插入" : "应用", filled: true)
            apply.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.applyText(text, insert: isReply)
            }, for: .touchUpInside)
            let actions = UIStackView(arrangedSubviews: [preview, apply])
            actions.axis = .horizontal
            actions.spacing = 5
            actions.setContentHuggingPriority(.required, for: .horizontal)
            let row = makeRow(left: tag, right: actions)
            let body = makeLabel(text, size: 12)
            contentStack.addArrangedSubview(makeCard([row, body], spacing: 5))
        }
        let expected = store.config.replySettings.resultCount
        let suffix = items.count < expected ? "（结果不足 \(expected) 条，可重新生成或换模式）" : ""
        let footerHint = makeLabel("同一模式出 \(items.count) 条；点上方模式可重新生成。\(suffix)", size: 10, color: .tertiaryLabel)
        let hintRow = UIStackView()
        hintRow.axis = .horizontal
        hintRow.spacing = 6
        hintRow.alignment = .center
        hintRow.addArrangedSubview(footerHint)
        hintRow.addArrangedSubview(makeClearAllButton())
        contentStack.addArrangedSubview(hintRow)
    }

    private func renderPlainFallback(_ text: String) {
        let warning = makeLabel("模型未按 JSON 返回：已过滤思考内容，下面可直接修改后应用。", size: 11, weight: .semibold, color: .brown)
        let textView = UITextView()
        textView.text = text
        textView.font = .systemFont(ofSize: 12)
        textView.backgroundColor = .secondarySystemGroupedBackground
        textView.layer.cornerRadius = 8
        textView.layer.borderWidth = 1
        textView.layer.borderColor = UIColor.separator.cgColor
        textView.isEditable = true
        textView.heightAnchor.constraint(equalToConstant: 72).isActive = true
        plainTextView = textView

        let regen = makeSmallButton("重新生成", filled: false)
        regen.addAction(UIAction { [weak self] _ in
            guard let self, let mode = self.lastMode else { return }
            self.generate(mode: mode)
        }, for: .touchUpInside)
        let copy = makeSmallButton("复制", filled: false)
        copy.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            UIPasteboard.general.string = self.plainTextView?.text ?? text
        }, for: .touchUpInside)
        let apply = makeSmallButton(shouldInsertReply ? "插入" : "应用", filled: true)
        apply.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let edited = self.plainTextView?.text ?? text
            self.applyText(edited, insert: self.shouldInsertReply)
        }, for: .touchUpInside)
        let buttons = makeRow(left: regen, right: makeRow(left: copy, right: apply))

        let clearRow = UIStackView(arrangedSubviews: [UIView(), makeClearAllButton()])
        clearRow.axis = .horizontal
        clearRow.alignment = .center
        let card = makeCard([warning, textView, buttons, clearRow], spacing: 6)
        card.backgroundColor = UIColor.systemOrange.withAlphaComponent(0.08)
        contentStack.addArrangedSubview(card)
        contentStack.addArrangedSubview(makeLabel("JSON 数组返回时会按多条卡片展示；非 JSON 走这个可编辑文本区。思考内容（reasoning / <think>）不会显示，也不会写入输入框。", size: 10, color: .tertiaryLabel))
    }

    private func renderPreview(_ text: String, index: Int) {
        let title = makeLabel("预览 · 方案 \(index + 1)", size: 12, weight: .semibold, color: .systemIndigo)
        var views: [UIView] = [title]
        if currentTab != .reply, !lastOriginalText.isEmpty {
            let originalCard = makeLabel("原文：\(lastOriginalText)", size: 11, color: .secondaryLabel)
            originalCard.numberOfLines = 0
            views.append(originalCard)
        }
        let resultCard = makeLabel(text, size: 13, weight: .medium)
        resultCard.numberOfLines = 0
        views.append(resultCard)
        let anti = makeLabel("P1 才做逐词 diff 高亮；当前只展示原文与改写后全文。", size: 10, color: .tertiaryLabel)
        if currentTab != .reply, !lastOriginalText.isEmpty {
            views.append(anti)
        }
        let regen = makeSmallButton("重新生成", filled: false)
        regen.addAction(UIAction { [weak self] _ in
            guard let self, let mode = self.lastMode else { return }
            self.generate(mode: mode)
        }, for: .touchUpInside)
        let copy = makeSmallButton("复制", filled: false)
        copy.addAction(UIAction { [weak self] _ in
            UIPasteboard.general.string = text
        }, for: .touchUpInside)
        let apply = makeSmallButton(shouldInsertReply ? "插入" : "应用到输入框", filled: true)
        apply.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.applyText(text, insert: self.shouldInsertReply)
        }, for: .touchUpInside)
        let back = makeSmallButton("返回", filled: false)
        back.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.state = .results(self.lastResults)
            self.render()
        }, for: .touchUpInside)
        let buttons = makeRow(left: regen, right: makeRow(left: copy, right: apply))
        views.append(buttons)
        let footer = UIStackView(arrangedSubviews: [back, UIView(), makeClearAllButton()])
        footer.axis = .horizontal
        footer.spacing = 6
        footer.alignment = .center
        views.append(footer)
        contentStack.addArrangedSubview(makeCard(views, spacing: 6))
    }

    private func renderError(_ message: String, retryable: Bool) {
        let label = makeLabel(message, size: 12, weight: .medium, color: .systemRed)
        let card = makeCard([label], spacing: 4)
        card.backgroundColor = UIColor.systemRed.withAlphaComponent(0.08)
        contentStack.addArrangedSubview(card)

        let retry = makeSmallButton("重试", filled: false)
        retry.addAction(UIAction { [weak self] _ in
            guard let self, let mode = self.lastMode else { return }
            self.generate(mode: mode)
        }, for: .touchUpInside)
        let copyPath = makeSmallButton("复制错误信息", filled: false)
        copyPath.addAction(UIAction { _ in
            UIPasteboard.general.string = message
        }, for: .touchUpInside)
        let close = makeSmallButton("返回", filled: false)
        close.addAction(UIAction { [weak self] _ in
            self?.state = .idle
            self?.render()
        }, for: .touchUpInside)
        var buttons: [UIView] = []
        if retryable, lastMode != nil { buttons.append(retry) }
        buttons.append(copyPath)
        buttons.append(close)
        contentStack.addArrangedSubview(makeRow(buttons: buttons))
    }

    /// 清空输入框全部内容（输入框里的文字都位于光标之前）
    private func clearInputTapped() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        if !before.isEmpty {
            for _ in 0..<before.count {
                textDocumentProxy.deleteBackward()
            }
        }
        draftSnapshot = ""
        undoAppliedText = nil
        undoOriginalText = nil
        undoWasInsert = false
        hintLabel.text = "已清空输入框"
        refreshDraft()
        render()
    }

    /// 清空当前所有 AI 回答，并清除缓存，下一次点模式会重新生成
    private func clearAllAnswers() {
        requestTask?.cancel()
        requestTask = nil
        lastResults = []
        lastMode = nil
        responseCache.removeAll()
        SharedResults.clear()
        state = .idle
        hintLabel.text = "已清空所有 AI 回答"
        renderModeButtons()
        render()
    }

    private func makeClearAllButton() -> UIButton {
        let clear = makeSmallButton("清空所有回答", filled: false, destructive: true)
        clear.addAction(UIAction { [weak self] _ in
            self?.clearAllAnswers()
        }, for: .touchUpInside)
        return clear
    }

    // MARK: - Apply / Undo

    private func applyText(_ text: String, insert: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let maxChars = max(100, store.config.general.maxInputChars)
        let proxyDraft = textDocumentProxy.documentContextBeforeInput ?? ""
        let currentDraft = proxyDraft.count > maxChars ? String(proxyDraft.suffix(maxChars)) : proxyDraft
        if insert {
            textDocumentProxy.insertText(trimmed)
            undoWasInsert = true
            undoOriginalText = nil
            undoAppliedText = trimmed
        } else {
            if currentDraft.isEmpty {
                textDocumentProxy.insertText(trimmed)
                undoWasInsert = true
                undoOriginalText = ""
                undoAppliedText = trimmed
            } else {
                replaceRecentText(from: currentDraft, to: trimmed)
                undoWasInsert = false
                undoOriginalText = currentDraft
                undoAppliedText = trimmed
            }
            draftSnapshot = trimmed
        }
        state = .idle
        hintLabel.text = insert ? "已插入输入框，可继续编辑后发送" : "已应用到输入框，可点“撤销替换”"
        render()
    }

    private func replaceRecentText(from old: String, to new: String) {
        let oldChars = Array(old)
        let newChars = Array(new)
        var prefix = 0
        while prefix < oldChars.count && prefix < newChars.count && oldChars[prefix] == newChars[prefix] {
            prefix += 1
        }
        let deleteCount = oldChars.count - prefix
        if deleteCount > 0 {
            for _ in 0..<deleteCount {
                textDocumentProxy.deleteBackward()
            }
        }
        if prefix < newChars.count {
            textDocumentProxy.insertText(String(newChars[prefix...]))
        }
    }

    private func undoLastApply() {
        guard let applied = undoAppliedText else { return }
        if undoWasInsert {
            for _ in 0..<applied.count {
                textDocumentProxy.deleteBackward()
            }
        } else if let original = undoOriginalText {
            replaceRecentText(from: applied, to: original)
            draftSnapshot = original
        }
        undoAppliedText = nil
        undoOriginalText = nil
        undoWasInsert = false
        hintLabel.text = "已撤销上一次替换"
        render()
    }

    // MARK: - Persona Panel

    private func showPersonaPanel() {
        panelPersonaID = selectedPersonaID
        panelRelationship = relationship
        panelIntimacy = intimacy
        panelLength = lengthValue
        panelTone = toneValue
        panelEmoji = emojiValue
        rebuildPersonaPanel()
        personaOverlay.isHidden = false
    }

    private func rebuildPersonaPanel() {
        personaOverlay.subviews.forEach { $0.removeFromSuperview() }

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsVerticalScrollIndicator = false
        personaOverlay.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: personaOverlay.leadingAnchor, constant: 10),
            scroll.trailingAnchor.constraint(equalTo: personaOverlay.trailingAnchor, constant: -10),
            scroll.topAnchor.constraint(equalTo: personaOverlay.topAnchor, constant: 8),
            scroll.bottomAnchor.constraint(equalTo: personaOverlay.bottomAnchor, constant: -8),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])

        // Header
        let header = makeLabel("人设与参数", size: 14, weight: .bold)
        let close = makeSmallButton("关闭", filled: false)
        close.addAction(UIAction { [weak self] _ in
            self?.personaOverlay.isHidden = true
        }, for: .touchUpInside)
        stack.addArrangedSubview(makeRow(left: header, right: close))

        // Personas
        stack.addArrangedSubview(makeLabel("当前人设", size: 11, weight: .semibold, color: .secondaryLabel))
        let personas = store.config.personas.filter { $0.isEnabled }
        let personaNames = personas.map { $0.name }
        let selectedPersonaIndex = personas.firstIndex(where: { $0.id == panelPersonaID }) ?? 0
        let personaRow = makeChipSelector(items: personaNames, selectedIndex: selectedPersonaIndex) { [weak self] index in
            guard let self, personas.indices.contains(index) else { return }
            self.panelPersonaID = personas[index].id
            self.rebuildPersonaPanel()
        }
        stack.addArrangedSubview(personaRow)

        // Relationship
        stack.addArrangedSubview(makeLabel("关系", size: 11, weight: .semibold, color: .secondaryLabel))
        let relations = AppConfig.relationships
        let relIndex = relations.firstIndex(of: panelRelationship) ?? 1
        let relRow = makeChipSelector(items: relations, selectedIndex: relIndex) { [weak self] index in
            guard relations.indices.contains(index) else { return }
            self?.panelRelationship = relations[index]
            self?.rebuildPersonaPanel()
        }
        stack.addArrangedSubview(relRow)

        // Sliders
        stack.addArrangedSubview(makeSliderRow(title: "亲密度", value: panelIntimacy) { [weak self] value in
            self?.panelIntimacy = value
        })
        stack.addArrangedSubview(makeSliderRow(title: "长度", value: panelLength) { [weak self] value in
            self?.panelLength = value
        })
        stack.addArrangedSubview(makeSliderRow(title: "语气强度", value: panelTone) { [weak self] value in
            self?.panelTone = value
        })
        stack.addArrangedSubview(makeSliderRow(title: "Emoji 数量", value: panelEmoji) { [weak self] value in
            self?.panelEmoji = value
        })

        let reset = makeSmallButton("恢复默认", filled: false)
        reset.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let cfg = self.store.config
            self.panelPersonaID = cfg.replySettings.defaultPersonaID ?? cfg.personas.first?.id
            self.panelRelationship = cfg.replySettings.relationship
            self.panelIntimacy = cfg.replySettings.intimacy
            self.panelLength = cfg.replySettings.length
            self.panelTone = cfg.replySettings.tone
            self.panelEmoji = cfg.replySettings.emojiCount
            self.rebuildPersonaPanel()
        }, for: .touchUpInside)
        let apply = makeSmallButton("应用参数", filled: true)
        apply.addAction(UIAction { [weak self] _ in
            self?.applyPersonaPanel()
        }, for: .touchUpInside)
        stack.addArrangedSubview(makeRow(left: reset, right: apply))
        stack.addArrangedSubview(makeLabel("参数只影响本次及后续生成，并保存为新的默认值；上下文不落盘。", size: 10, color: .tertiaryLabel))
    }

    private func applyPersonaPanel() {
        selectedPersonaID = panelPersonaID
        relationship = panelRelationship
        intimacy = panelIntimacy
        lengthValue = panelLength
        toneValue = panelTone
        emojiValue = panelEmoji
        store.update { cfg in
            cfg.replySettings.defaultPersonaID = self.panelPersonaID ?? cfg.personas.first?.id
            cfg.replySettings.relationship = self.panelRelationship
            cfg.replySettings.intimacy = self.panelIntimacy
            cfg.replySettings.length = self.panelLength
            cfg.replySettings.tone = self.panelTone
            cfg.replySettings.emojiCount = self.panelEmoji
        }
        personaOverlay.isHidden = true
        render()
    }

    // MARK: - Reusable UI Helpers

    private func makeLabel(
        _ text: String,
        size: CGFloat,
        weight: UIFont.Weight = .regular,
        color: UIColor = .label
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private func makeSmallButton(_ title: String, filled: Bool, destructive: Bool = false) -> UIButton {
        let button = UIButton(type: .system)
        configureSmallButton(button, title: title, filled: filled, destructive: destructive)
        return button
    }

    private func makeCard(_ views: [UIView], spacing: CGFloat = 6) -> UIView {
        let card = UIView()
        card.backgroundColor = .secondarySystemGroupedBackground
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 1
        card.layer.borderColor = UIColor.separator.cgColor

        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = spacing
        stack.alignment = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 9),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -9),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10)
        ])
        return card
    }

    private func makeRow(left: UIView, right: UIView) -> UIStackView {
        let row = UIStackView(arrangedSubviews: [left, UIView(), right])
        row.axis = .horizontal
        row.spacing = 6
        row.alignment = .center
        return row
    }

    private func makeRow(buttons: [UIView]) -> UIStackView {
        let row = UIStackView(arrangedSubviews: buttons)
        row.axis = .horizontal
        row.spacing = 6
        row.alignment = .center
        row.distribution = .fillEqually
        return row
    }

    private func makeChipSelector(
        items: [String],
        selectedIndex: Int,
        onSelect: @escaping (Int) -> Void
    ) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 34)
        ])
        for (index, title) in items.enumerated() {
            var cfg = index == selectedIndex ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
            cfg.title = title
            cfg.cornerStyle = .capsule
            cfg.baseBackgroundColor = .systemIndigo
            cfg.baseForegroundColor = index == selectedIndex ? .white : .systemIndigo
            cfg.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
            cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
                return out
            }
            let button = UIButton(configuration: cfg)
            button.addAction(UIAction { _ in onSelect(index) }, for: .touchUpInside)
            stack.addArrangedSubview(button)
        }
        return scroll
    }

    private func makeSliderRow(title: String, value: Double, onChange: @escaping (Double) -> Void) -> UIView {
        let titleLabel = makeLabel("\(title)  \(Int((value * 100).rounded()))%", size: 11, weight: .medium, color: .secondaryLabel)
        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = Float(value)
        slider.addAction(UIAction { [weak titleLabel] _ in
            let v = Double(slider.value)
            onChange(Double(slider.value))
            titleLabel?.text = "\(title)  \(Int((v * 100).rounded()))%"
        }, for: .valueChanged)
        let stack = UIStackView(arrangedSubviews: [titleLabel, slider])
        stack.axis = .vertical
        stack.spacing = 2
        return stack
    }

    private func uiColor(hex: String) -> UIColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        if cleaned.count == 6 {
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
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
}
