import UIKit

final class KeyboardViewController: UIInputViewController {

    // MARK: - State

    private let store = ConfigStore.shared
    private let coordinator = AICoordinator()
    private let writer = TextWriter()
    private let clipboard = ClipboardWatcher()

    private enum Layer {
        case base
        case ai
    }

    private var layer: Layer = .base
    private var aiTab: KeyboardTab = .reply
    private var lastAITab: KeyboardTab = .reply
    private var rememberedModeID: [KeyboardTab: UUID] = [:]

    private var contextMessages: [String] = []
    private var draftSnapshot: String = ""
    private var selectedTextSnapshot: String = ""
    private var draftTruncated: Bool = false
    private var insightExpanded: Bool = false
    private var hasNewClipboard: Bool = false

    private var requestSucceeded = false
    private var effectiveFullAccess = true

    private var heightConstraint: NSLayoutConstraint!
    private var toastWorkItem: DispatchWorkItem?
    private var plainTextView: UITextView?
    private var personaSheet: PersonaSheetView?

    // MARK: - Views

    private let rootStack = UIStackView()
    private let topBarHost = UIView()
    private let bodyHost = UIView()
    private let baseLayer = UIView()
    private let aiLayer = UIView()
    private let toastContainer = UIView()
    private let toastStack = UIStackView()
    private let toastLabel = UILabel()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        refreshFullAccess()
        setupUI()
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
        hidePersonaSheet(renderAfter: false)
        coordinator.cancel(keepPartial: true)
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        refreshDraft()
        if layer == .base {
            renderBase()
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
        view.backgroundColor = .systemGroupedBackground

        heightConstraint = view.heightAnchor.constraint(equalToConstant: 296)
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

        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            rootStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            rootStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 6),
            rootStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            topBarHost.heightAnchor.constraint(equalToConstant: 36)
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

    private func renderAll() {
        if layer == .base {
            setHeight(296)
            baseLayer.isHidden = false
            aiLayer.isHidden = true
        } else {
            setHeight(300)
            baseLayer.isHidden = true
            aiLayer.isHidden = false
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
        let raw = proxy.documentContextBeforeInput ?? ""
        let maxChars = max(100, store.config.general.maxInputChars)
        draftTruncated = raw.count > maxChars
        draftSnapshot = draftTruncated ? String(raw.suffix(maxChars)) : raw

        let selection = proxy.selectedText ?? ""
        selectedTextSnapshot = selection.count > maxChars ? String(selection.prefix(maxChars)) : selection
    }

    private func currentPersona() -> Persona? {
        let object = store.selectedObject
        if let personaID = object.personaID, let matched = store.config.personas.first(where: { $0.id == personaID }) {
            return matched
        }
        return store.config.persona(id: nil)
    }

    private func modeFor(tab: KeyboardTab) -> ModeConfig? {
        let list = store.config.enabledModes(scope: ModeScope(tab: tab))
        if let id = rememberedModeID[tab], let matched = list.first(where: { $0.id == id }) {
            return matched
        }
        return list.first
    }

    /// 各 tab 的输入源：帮我回 = 最新剪贴板消息（上下文不含它）；帮我改/翻译 = 选区优先，其次草稿
    private func buildInputs(tab: KeyboardTab) -> (input: String, context: [String]) {
        let draft = draftSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        let selection = selectedTextSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        switch tab {
        case .reply:
            if let latest = contextMessages.last?.trimmingCharacters(in: .whitespacesAndNewlines), !latest.isEmpty {
                return (latest, Array(contextMessages.dropLast()))
            }
            return (draftSnapshot, [])
        case .rewrite:
            return (selection.isEmpty ? draftSnapshot : selectedTextSnapshot, contextMessages)
        case .translate:
            return (selection.isEmpty ? draftSnapshot : selectedTextSnapshot, [])
        }
    }

    private func hasInput(for tab: KeyboardTab) -> Bool {
        let pair = buildInputs(tab: tab)
        return !pair.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func emptyInputHint(for tab: KeyboardTab) -> String {
        switch tab {
        case .reply: return "先复制对方的微信消息，或直接打字写一句"
        case .rewrite: return "先打一段草稿，或在输入框选中要改的句子"
        case .translate: return "先打或选中要翻译的内容"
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
            renderBase()
        } else {
            renderAI()
        }
        if announce {
            showToast("已读取剪贴板 \(parts.count) 条消息", duration: 1.5)
        }
    }

    private func clearContext() {
        contextMessages.removeAll()
        renderBase()
    }

    // MARK: - Top Bar

    private func renderTopBar() {
        topBarHost.subviews.forEach { $0.removeFromSuperview() }
        let bar: UIStackView

        if layer == .base {
            let object = store.selectedObject
            let objectButton = UIFactory.button(
                "对象 · \(object.name)",
                filled: false,
                color: .systemIndigo,
                fontSize: 11,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 9, bottom: 6, trailing: 9)
            )
            objectButton.addAction(UIAction { [weak self] _ in
                self?.presentPersonaSheet()
            }, for: .touchUpInside)

            let personaButton = UIFactory.button(
                "人设 · \(currentPersona()?.name ?? "未选")",
                filled: false,
                color: .systemGray,
                fontSize: 11,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 9, bottom: 6, trailing: 9)
            )
            personaButton.addAction(UIAction { [weak self] _ in
                self?.presentPersonaSheet()
            }, for: .touchUpInside)

            let spacer = UIView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            var items: [UIView] = [objectButton, personaButton, spacer]

            if hasNewClipboard {
                let readPill = UIFactory.button(
                    "新剪贴板 · 读取",
                    filled: true,
                    color: .systemIndigo,
                    fontSize: 11,
                    capsule: true,
                    insets: NSDirectionalEdgeInsets(top: 6, leading: 9, bottom: 6, trailing: 9)
                )
                readPill.addAction(UIAction { [weak self] _ in
                    self?.readClipboardIntoContext()
                }, for: .touchUpInside)
                items.append(readPill)
            }

            let aiTitle = coordinator.hasResult ? "AI •" : "AI"
            let aiButton = UIFactory.button(
                aiTitle,
                filled: true,
                color: .systemIndigo,
                fontSize: 12,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12)
            )
            aiButton.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.openAI(tab: self.lastAITab, trigger: .reenterTab, auto: true)
            }, for: .touchUpInside)
            items.append(aiButton)

            let collapse = UIFactory.button(
                "收起",
                filled: false,
                color: .systemGray,
                fontSize: 11,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 9, bottom: 6, trailing: 9)
            )
            collapse.addAction(UIAction { [weak self] _ in
                self?.dismissKeyboard()
            }, for: .touchUpInside)
            items.append(collapse)

            bar = UIFactory.hstack(items, spacing: 5)
        } else {
            let close = UIFactory.button(
                "×",
                filled: false,
                color: .systemGray,
                fontSize: 15,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 4, leading: 9, bottom: 4, trailing: 9)
            )
            close.addAction(UIAction { [weak self] _ in
                self?.exitAI(cancel: true)
            }, for: .touchUpInside)

            let segment = UISegmentedControl(items: KeyboardTab.allCases.map { $0.title })
            segment.selectedSegmentIndex = KeyboardTab.allCases.firstIndex(of: aiTab) ?? 0
            segment.setContentHuggingPriority(.defaultLow, for: .horizontal)
            segment.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            segment.addAction(UIAction { [weak self, weak segment] _ in
                guard let self else { return }
                self.aiTabChanged(index: segment?.selectedSegmentIndex ?? 0)
            }, for: .valueChanged)

            let personaButton = UIFactory.button(
                "人设 · \(currentPersona()?.name ?? "未选")",
                filled: false,
                color: .systemIndigo,
                fontSize: 11,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 5, leading: 8, bottom: 5, trailing: 8)
            )
            personaButton.addAction(UIAction { [weak self] _ in
                self?.presentPersonaSheet()
            }, for: .touchUpInside)

            bar = UIFactory.hstack([close, segment, personaButton], spacing: 5)
        }

        topBarHost.addSubview(bar)
        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: topBarHost.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: topBarHost.trailingAnchor),
            bar.topAnchor.constraint(equalTo: topBarHost.topAnchor, constant: 2),
            bar.bottomAnchor.constraint(equalTo: topBarHost.bottomAnchor, constant: -2)
        ])
    }

    // MARK: - Base Layer (输入助手，P0 不含九宫格按键)

    private func renderBase() {
        baseLayer.subviews.forEach { $0.removeFromSuperview() }

        if restrictedMode {
            renderShared(into: baseLayer, compact: true)
            return
        }

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .fill

        stack.addArrangedSubview(makeSourceCard())
        stack.addArrangedSubview(makeQuickActions())

        let keyboardButton = UIFactory.button(
            "切换系统键盘",
            filled: false,
            color: .systemGray,
            fontSize: 11,
            capsule: true,
            insets: NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        )
        keyboardButton.addAction(UIAction { [weak self] _ in
            self?.advanceToNextInputMode()
        }, for: .touchUpInside)
        keyboardButton.setContentHuggingPriority(.required, for: .horizontal)
        keyboardButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        let hint = UIFactory.label("需要打字时切到系统键盘，打完再切回", size: 10, color: .tertiaryLabel, lines: 1)
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        stack.addArrangedSubview(UIFactory.hstack([keyboardButton, hint], spacing: 6))

        baseLayer.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: baseLayer.topAnchor, constant: 2),
            stack.leadingAnchor.constraint(equalTo: baseLayer.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: baseLayer.trailingAnchor, constant: -2)
        ])
    }

    private func makeSourceCard() -> UIView {
        let draft = draftSnapshot
        let latest = contextMessages.last ?? ""
        var title = "还没有内容"
        var body = "在微信里复制对方消息，或切到系统键盘打一段草稿"
        var isPlaceholder = true
        let hasDraft = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if !contextMessages.isEmpty {
            title = "最近复制的消息 · 上下文 \(contextMessages.count) 条"
            body = latest
            isPlaceholder = false
        } else if hasDraft {
            title = "输入框草稿"
            body = draft
            isPlaceholder = false
        }

        let titleLabel = UIFactory.label(title, size: 11, weight: .semibold, color: .secondaryLabel, lines: 1)
        var headerItems: [UIView] = [titleLabel]
        if !contextMessages.isEmpty {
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
            headerItems.append(UIView())
            headerItems.append(clear)
        }
        let header = UIFactory.hstack(headerItems, spacing: 4)

        let bodyLabel = UIFactory.label(
            body,
            size: isPlaceholder ? 12 : 13,
            weight: isPlaceholder ? .regular : .medium,
            color: isPlaceholder ? .secondaryLabel : .label,
            lines: 2
        )
        bodyLabel.lineBreakMode = .byTruncatingTail

        var views: [UIView] = [header, bodyLabel]

        if !selectedTextSnapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            views.append(UIFactory.label("已选中 \(selectedTextSnapshot.count) 字：帮我改 / 翻译只处理选区", size: 10, color: .systemIndigo, lines: 1))
        } else if draftTruncated {
            views.append(UIFactory.label("草稿超过 \(max(100, store.config.general.maxInputChars)) 字，已截断处理", size: 10, color: .secondaryLabel, lines: 1))
        }
        return UIFactory.card(views, spacing: 4)
    }

    private func makeQuickActions() -> UIView {
        let specs: [(KeyboardTab, UIColor)] = [
            (.reply, .systemIndigo),
            (.rewrite, .systemBlue),
            (.translate, .systemTeal)
        ]
        var buttons: [UIView] = []
        for (tab, color) in specs {
            let button = UIFactory.button(
                tab.title,
                filled: tab == .reply,
                color: color,
                fontSize: 14,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 12, leading: 8, bottom: 12, trailing: 8)
            )
            button.addAction(UIAction { [weak self] _ in
                self?.quickActionTapped(tab)
            }, for: .touchUpInside)
            buttons.append(button)
        }
        let row = UIStackView(arrangedSubviews: buttons)
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.spacing = 6
        row.distribution = .fillEqually
        row.heightAnchor.constraint(equalToConstant: 48).isActive = true
        return row
    }

    private func quickActionTapped(_ tab: KeyboardTab) {
        lastAITab = tab
        openAI(tab: tab, trigger: .tapChip, auto: true)
    }

    // MARK: - Layer Transitions

    private func openAI(tab: KeyboardTab, trigger: Trigger, auto: Bool) {
        refreshDraft()
        lastAITab = tab
        aiTab = tab
        insightExpanded = false
        layer = .ai
        coordinator.setTab(tab)
        renderAll()
        guard auto else { return }
        if hasInput(for: tab) {
            startGeneration(trigger: trigger)
        } else if trigger == .tapChip {
            showToast(emptyInputHint(for: tab), duration: 2.5)
        }
    }

    private func aiTabChanged(index: Int) {
        let all = KeyboardTab.allCases
        let tab = all[max(0, min(index, all.count - 1))]
        guard tab != aiTab else { return }
        refreshDraft()
        lastAITab = tab
        aiTab = tab
        insightExpanded = false
        coordinator.setTab(tab)
        renderAll()
        if tab == .reply, store.config.general.autoGenerateReply, hasInput(for: .reply) {
            startGeneration(trigger: .reenterTab)
        }
    }

    private func exitAI(cancel: Bool) {
        layer = .base
        if cancel {
            coordinator.cancel(keepPartial: true)
        }
        renderAll()
    }

    // MARK: - Generation

    private func startGeneration(trigger: Trigger, mode explicit: ModeConfig? = nil) {
        guard !restrictedMode else {
            showToast("当前未开启完全访问，显示主 App 工作台结果", duration: 2.5)
            return
        }
        refreshDraft()
        guard let mode = explicit ?? modeFor(tab: aiTab) else {
            showToast("请先在主 App 添加「\(aiTab.title)」场景", duration: 2.5)
            return
        }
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
        guard let model = store.config.model(for: mode) else {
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

        rememberedModeID[aiTab] = mode.id
        insightExpanded = false
        let request = GenerateRequest(
            tab: aiTab,
            mode: mode,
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
        if layer == .ai {
            renderAI()
        } else {
            renderBase()
        }
    }

    // MARK: - AI Layer

    private func renderAI() {
        aiLayer.subviews.forEach { $0.removeFromSuperview() }
        plainTextView = nil

        if restrictedMode {
            renderShared(into: aiLayer, compact: false)
            return
        }

        let chipsRow = makeChipsRow()
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsVerticalScrollIndicator = false
        scroll.alwaysBounceVertical = false

        let content = UIStackView()
        content.translatesAutoresizingMaskIntoConstraints = false
        content.axis = .vertical
        content.spacing = 6
        content.alignment = .fill
        scroll.addSubview(content)

        aiLayer.addSubview(chipsRow)
        aiLayer.addSubview(scroll)

        NSLayoutConstraint.activate([
            chipsRow.topAnchor.constraint(equalTo: aiLayer.topAnchor, constant: 2),
            chipsRow.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            chipsRow.trailingAnchor.constraint(equalTo: aiLayer.trailingAnchor),
            chipsRow.heightAnchor.constraint(equalToConstant: 34),
            scroll.topAnchor.constraint(equalTo: chipsRow.bottomAnchor, constant: 6),
            scroll.leadingAnchor.constraint(equalTo: aiLayer.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: aiLayer.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: aiLayer.bottomAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 2),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -2),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])

        buildAIContent(into: content)
    }

    private func makeChipsRow() -> UIScrollView {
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

        if aiTab == .translate {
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
        }

        let modes = store.config.enabledModes(scope: ModeScope(tab: aiTab))
        if modes.isEmpty {
            row.addArrangedSubview(UIFactory.label("还没有「\(aiTab.title)」场景，请到主 App 添加", size: 11, color: .secondaryLabel, lines: 1))
            return scroll
        }
        let selectedID = coordinator.currentMode?.id ?? rememberedModeID[aiTab]
        for mode in modes {
            let color = UIFactory.color(hex: mode.colorHex)
            let chip = UIFactory.button(
                mode.name,
                filled: mode.id == selectedID,
                color: color,
                fontSize: 12,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 11, bottom: 6, trailing: 11)
            )
            chip.addAction(UIAction { [weak self] _ in
                self?.startGeneration(trigger: .tapChip, mode: mode)
            }, for: .touchUpInside)
            row.addArrangedSubview(chip)
        }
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
        switch coordinator.state {
        case .idle:
            content.addArrangedSubview(UIFactory.card([
                UIFactory.label(idleHint(), size: 12, color: .secondaryLabel)
            ], spacing: 0))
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
            content.addArrangedSubview(UIFactory.label("点卡片插入 · 左滑换一批 · 长按更多", size: 10, color: .tertiaryLabel, lines: 1))

        case .plain(let text):
            content.addArrangedSubview(makePlainEditor(text))

        case .failed(let message, let canRetry, let showDiag):
            content.addArrangedSubview(makeFailureCard(message: message, canRetry: canRetry, showDiag: showDiag))
        }
    }

    private func idleHint() -> String {
        let has = hasInput(for: aiTab)
        switch aiTab {
        case .reply:
            return has ? "点上面任意场景开始生成；也可以直接「继续打字」。" : "先复制对方的微信消息，或直接打字写一句草稿，再选场景生成。"
        case .rewrite:
            return has ? "选一个改写场景，或点「开始生成」；选中句子时只改选区。" : "先打一段草稿或在输入框选中一句，再点上面的场景。"
        case .translate:
            return has ? "选一个翻译场景开始；目标语言可在上方切换。" : "先打或选中要翻译的内容，再点上面的场景。"
        }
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
        textView.backgroundColor = .secondarySystemGroupedBackground
        textView.layer.cornerRadius = 10
        textView.layer.borderWidth = 1
        textView.layer.borderColor = UIColor.separator.cgColor
        textView.isEditable = true
        textView.isScrollEnabled = true
        textView.heightAnchor.constraint(equalToConstant: 78).isActive = true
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

    // MARK: - Shared Results (受限模式 / TrollStore 兜底)

    private func renderShared(into container: UIView, compact: Bool) {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.showsVerticalScrollIndicator = false
        container.addSubview(scroll)

        let stack = UIStackView()
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 6
        stack.alignment = .fill
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])

        guard let payload = SharedResults.load() else {
            stack.addArrangedSubview(UIFactory.card([
                UIFactory.label("先在主 App 生成", size: 12, weight: .semibold),
                UIFactory.label("当前环境下键盘扩展无法联网：打开「AI 聊天键盘」App → 工作台 输入内容并生成，结果会自动出现在这里，点一下即可插入。", size: 11, color: .secondaryLabel)
            ]))
            return
        }

        stack.addArrangedSubview(UIFactory.label(
            "主 App 工作台 · \(payload.tabTitle) · \(relativeTimeText(payload.timestamp))",
            size: 11,
            weight: .semibold,
            color: .systemIndigo,
            lines: 1
        ))
        if let insight = payload.insight, !insight.isEmpty {
            stack.addArrangedSubview(makeInsightView(insight))
        }
        for (index, item) in payload.items.enumerated() {
            let card = ReplyCardView(text: item, index: index, isStreaming: false, compact: compact)
            card.onTap = { [weak self] in
                self?.applySharedText(item, tabRaw: payload.tab)
            }
            stack.addArrangedSubview(card)
        }
        let clear = UIFactory.button("清空", filled: false, color: .systemGray, fontSize: 11, capsule: true)
        clear.addAction(UIAction { [weak self] _ in
            SharedResults.clear()
            self?.renderAll()
        }, for: .touchUpInside)
        clear.setContentHuggingPriority(.required, for: .horizontal)
        stack.addArrangedSubview(UIFactory.hstack([UIView(), clear], spacing: 0))
    }

    private func applySharedText(_ text: String, tabRaw: String) {
        let tab = KeyboardTab(rawValue: tabRaw) ?? .reply
        let replaceDraft = tab != .reply
        let maxChars = max(100, store.config.general.maxInputChars)
        guard writer.apply(text, replaceDraft: replaceDraft, proxy: textDocumentProxy, maxChars: maxChars) != nil else {
            return
        }
        refreshDraft()
        if layer == .ai {
            renderAI()
        } else {
            renderBase()
        }
        showToast(replaceDraft ? "已替换" : "已插入", actionTitle: "撤销", action: { [weak self] in
            self?.undoLastApply()
        }, duration: 4)
    }

    private func relativeTimeText(_ timestamp: Double) -> String {
        let diff = max(0, Date().timeIntervalSince1970 - timestamp)
        if diff < 60 { return "刚刚" }
        if diff < 3600 { return "\(Int(diff / 60)) 分钟前" }
        if diff < 86400 { return "\(Int(diff / 3600)) 小时前" }
        return "\(Int(diff / 86400)) 天前"
    }

    // MARK: - Writeback

    private func applyResult(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let replaceDraft = aiTab != .reply || !store.config.replySettings.insertReply
        let maxChars = max(100, store.config.general.maxInputChars)
        guard writer.apply(trimmed, replaceDraft: replaceDraft, proxy: textDocumentProxy, maxChars: maxChars) != nil else {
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
            renderBase()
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
