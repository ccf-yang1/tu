import UIKit

/// 对象与人设面板（覆盖在键盘区域内的半屏面板，不依赖系统 present）：
/// 对象 chips → 关系 chips → 亲密度滑杆 → 人设 chips → 更多参数折叠（长度 / 语气 / Emoji）。
/// 选中即生效（直接写回配置），没有「应用参数」按钮。
final class PersonaSheetView: UIView {
    var onChanged: (() -> Void)?
    var onClose: (() -> Void)?
    var onCreateObject: ((String) -> Void)?

    private let store = ConfigStore.shared
    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var showAdvanced = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsVerticalScrollIndicator = false
        addSubview(scrollView)

        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 8
        stack.alignment = .fill
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Content

    func rebuild() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        let cfg = store.config
        let objects = cfg.objects
        let object = store.selectedObject
        let enabledPersonas = cfg.personas.filter { $0.isEnabled }

        // Header
        let title = UIFactory.label("对象与人设", size: 15, weight: .bold, lines: 1)
        let done = UIFactory.button(
            "完成",
            filled: true,
            fontSize: 12,
            capsule: true,
            insets: NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12)
        )
        done.addAction(UIAction { [weak self] _ in
            self?.onClose?()
        }, for: .touchUpInside)
        stack.addArrangedSubview(UIFactory.justify(title, done))

        // 对象
        stack.addArrangedSubview(UIFactory.label("对象（对谁聊）", size: 11, weight: .semibold, color: .secondaryLabel))
        let objectTitles = objects.map { $0.name } + ["＋ 新建"]
        let objectIndex = objects.firstIndex(where: { $0.id == object.id })
        stack.addArrangedSubview(makeChips(titles: objectTitles, selectedIndex: objectIndex) { [weak self] index in
            guard let self else { return }
            if index < objects.count {
                self.store.selectObject(objects[index].id)
                self.rebuild()
                self.onChanged?()
            } else {
                self.promptNewObject()
            }
        })

        // 关系
        stack.addArrangedSubview(UIFactory.label("关系", size: 11, weight: .semibold, color: .secondaryLabel))
        let relations = AppConfig.relationships
        let relationIndex = relations.firstIndex(of: object.relation) ?? 1
        stack.addArrangedSubview(makeChips(titles: relations, selectedIndex: relationIndex) { [weak self] index in
            guard let self, relations.indices.contains(index) else { return }
            self.updateSelectedObject { $0.relation = relations[index] }
            self.rebuild()
            self.onChanged?()
        })

        // 亲密度
        stack.addArrangedSubview(makeSliderRow(
            title: "亲密度",
            value: object.intimacy,
            display: { "\(Int(($0 * 100).rounded()))%" },
            onChange: { [weak self] value in
                self?.updateSelectedObject { $0.intimacy = value }
            },
            onEnd: { [weak self] in self?.onChanged?() }
        ))

        // 人设
        stack.addArrangedSubview(UIFactory.label("我的人设（说话身份 / 语气）", size: 11, weight: .semibold, color: .secondaryLabel))
        let personaTitles = enabledPersonas.map { $0.emoji.isEmpty ? $0.name : "\($0.emoji) \($0.name)" }
        let activePersonaID = currentPersonaID(cfg: cfg, object: object)
        let personaIndex = enabledPersonas.firstIndex(where: { $0.id == activePersonaID })
        stack.addArrangedSubview(makeChips(titles: personaTitles, selectedIndex: personaIndex) { [weak self] index in
            guard let self, enabledPersonas.indices.contains(index) else { return }
            let personaID = enabledPersonas[index].id
            self.updateSelectedObject { $0.personaID = personaID }
            self.store.update { cfg in cfg.replySettings.defaultPersonaID = personaID }
            self.rebuild()
            self.onChanged?()
        })

        // 更多参数（折叠）
        let advancedTitle = showAdvanced ? "收起更多参数" : "更多参数（长度 / 语气 / Emoji）"
        let advanced = UIFactory.button(
            advancedTitle,
            filled: false,
            color: .secondaryLabel,
            fontSize: 11,
            capsule: true
        )
        advanced.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.showAdvanced.toggle()
            self.rebuild()
        }, for: .touchUpInside)
        stack.addArrangedSubview(advanced)

        if showAdvanced {
            let settings = cfg.replySettings
            stack.addArrangedSubview(makeSliderRow(
                title: "长度",
                value: settings.length,
                display: { PromptBuilder.lengthLabel($0) },
                onChange: { [weak self] value in self?.store.update { $0.replySettings.length = value } },
                onEnd: { [weak self] in self?.onChanged?() }
            ))
            stack.addArrangedSubview(makeSliderRow(
                title: "语气强度",
                value: settings.tone,
                display: { PromptBuilder.toneLabel($0) },
                onChange: { [weak self] value in self?.store.update { $0.replySettings.tone = value } },
                onEnd: { [weak self] in self?.onChanged?() }
            ))
            stack.addArrangedSubview(makeSliderRow(
                title: "Emoji 数量",
                value: settings.emojiCount,
                display: { PromptBuilder.emojiLabel($0) },
                onChange: { [weak self] value in self?.store.update { $0.replySettings.emojiCount = value } },
                onEnd: { [weak self] in self?.onChanged?() }
            ))
        }

        stack.addArrangedSubview(UIFactory.label("选中即生效；偏好按对象记住。", size: 10, color: .tertiaryLabel))
    }

    private func currentPersonaID(cfg: AppConfig, object: ObjectProfile) -> UUID? {
        if let id = object.personaID, let matched = cfg.personas.first(where: { $0.id == id }) {
            return matched.id
        }
        return cfg.persona(id: nil)?.id
    }

    private func updateSelectedObject(_ mutate: (inout ObjectProfile) -> Void) {
        let id = store.selectedObject.id
        store.update { cfg in
            guard let index = cfg.objects.firstIndex(where: { $0.id == id }) else { return }
            mutate(&cfg.objects[index])
        }
    }

    private func promptNewObject() {
        let alert = UIAlertController(title: "新建对象", message: "给这个聊天对象起个名字", preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "例如：小林"
            field.autocapitalizationType = .none
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建", style: .default) { [weak self, weak alert] _ in
            let raw = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = raw.isEmpty ? "新对象" : raw
            self?.onCreateObject?(name)
        })
        topViewController()?.present(alert, animated: true)
    }

    private func topViewController() -> UIViewController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }

    // MARK: - Builders

    private func makeChips(titles: [String], selectedIndex: Int?, onSelect: @escaping (Int) -> Void) -> UIScrollView {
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
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
            scroll.heightAnchor.constraint(equalToConstant: 34)
        ])

        for (index, title) in titles.enumerated() {
            let button = UIFactory.button(
                title,
                filled: index == selectedIndex,
                color: .systemIndigo,
                fontSize: 12,
                capsule: true,
                insets: NSDirectionalEdgeInsets(top: 6, leading: 11, bottom: 6, trailing: 11)
            )
            button.addAction(UIAction { _ in onSelect(index) }, for: .touchUpInside)
            row.addArrangedSubview(button)
        }
        return scroll
    }

    private func makeSliderRow(
        title: String,
        value: Double,
        display: @escaping (Double) -> String,
        onChange: @escaping (Double) -> Void,
        onEnd: @escaping () -> Void
    ) -> UIView {
        let valueLabel = UIFactory.label(display(value), size: 11, weight: .semibold, color: .secondaryLabel, lines: 1)
        let titleLabel = UIFactory.label(title, size: 12, weight: .medium, lines: 1)

        let slider = UISlider()
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = Float(value)
        slider.addAction(UIAction { [weak valueLabel] _ in
            let v = Double(slider.value)
            valueLabel?.text = display(v)
            onChange(v)
        }, for: .valueChanged)
        slider.addAction(UIAction { _ in
            onEnd()
        }, for: [.touchUpInside, .touchUpOutside, .touchCancel])

        let header = UIFactory.justify(titleLabel, valueLabel)
        return UIFactory.vstack([header, slider], spacing: 2)
    }
}
