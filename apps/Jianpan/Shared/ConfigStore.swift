import Foundation
import Combine

final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()
    static let appGroupID = "group.com.jianpan.app"
    static let storageKey = "jianpan.appconfig.v1"
    static let selectedObjectKey = "jianpan.selectedObjectID"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    @Published var config: AppConfig {
        didSet { save() }
    }

    /// v2：当前对象档案（App Group 里记住上次选的对象）
    @Published var selectedObjectID: UUID? {
        didSet {
            guard oldValue != selectedObjectID else { return }
            if let id = selectedObjectID {
                defaults.set(id.uuidString, forKey: ConfigStore.selectedObjectKey)
            } else {
                defaults.removeObject(forKey: ConfigStore.selectedObjectKey)
            }
        }
    }

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? (UserDefaults(suiteName: ConfigStore.appGroupID) ?? .standard)

        var loaded: AppConfig?
        var needsSave = false
        if let data = self.defaults.data(forKey: ConfigStore.storageKey),
           let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) {
            if decoded.schemaVersion < 3 {
                // v1/v2 → v3：旧配置不能丢（模型、Key、人设、对象、模板全部保留；去掉模式）
                loaded = AppConfig.migrate(decoded)
                needsSave = true
            } else {
                loaded = decoded
            }
        }

        if let loaded {
            self.config = loaded
        } else {
            self.config = AppConfig.makeDefault()
            needsSave = true
        }

        var selected: UUID?
        if let raw = self.defaults.string(forKey: ConfigStore.selectedObjectKey) {
            selected = UUID(uuidString: raw)
        }
        self.selectedObjectID = selected

        normalizeIfNeeded()
        if needsSave { save() }
    }

    func save() {
        guard let data = try? encoder.encode(config) else { return }
        defaults.set(data, forKey: ConfigStore.storageKey)
    }

    func reload() {
        if let data = defaults.data(forKey: ConfigStore.storageKey),
           let decoded = try? decoder.decode(AppConfig.self, from: data) {
            if decoded.schemaVersion < 3 {
                config = AppConfig.migrate(decoded)
            } else {
                config = decoded
            }
        }
    }

    func update(_ mutate: (inout AppConfig) -> Void) {
        var copy = config
        mutate(&copy)
        config = copy
    }

    func resetToDefaults() {
        config = AppConfig.makeDefault()
        selectedObjectID = config.objects.first?.id
    }

    /// 当前对象：选中且仍存在的；否则第一个对象
    var selectedObject: ObjectProfile {
        if let id = selectedObjectID, let matched = config.objects.first(where: { $0.id == id }) {
            return matched
        }
        return config.objects.first ?? ObjectProfile(name: "对方", relation: config.replySettings.relationship, intimacy: config.replySettings.intimacy, personaID: config.replySettings.defaultPersonaID)
    }

    func selectObject(_ id: UUID) {
        selectedObjectID = id
        update { cfg in
            guard let index = cfg.objects.firstIndex(where: { $0.id == id }) else { return }
            cfg.objects[index].lastUsedAt = Date().timeIntervalSince1970
        }
    }

    private func normalizeIfNeeded() {
        var copy = config
        var changed = false
        if copy.models.isEmpty {
            copy = AppConfig.makeDefault()
            changed = true
        }
        if copy.models.first(where: { $0.isDefault }) == nil, !copy.models.isEmpty {
            copy.models[0].isDefault = true
            changed = true
        }
        // 是否已经有过预设人设（v2.7+ 初始化过）：有则说明缺失的预设是用户主动删掉的
        let hadPresetHistory = copy.presetSeedingVersion >= 1
            || copy.personas.contains { $0.isPreset || $0.role == "预设人设" }
            || !copy.deletedPresetNames.isEmpty
        if copy.personas.isEmpty {
            if hadPresetHistory {
                copy.personas = [Persona(name: "默认人设", role: "自定义", personaDescription: "直接、自然、短句为主。", exampleMessage: "")]
            } else {
                let seeds = AppConfig.makeDefault().personas.filter { !copy.deletedPresetNames.contains($0.name) }
                copy.personas = seeds.isEmpty
                    ? [Persona(name: "默认人设", role: "自定义", personaDescription: "直接、自然、短句为主。", exampleMessage: "")]
                    : seeds
            }
            changed = true
        }
        // 已下线的预设人设（暖男 / 暧昧拉扯 / 情场高手）：旧配置里自动移除，默认人设/对象绑定回退到「高情商」
        let retiredPresetNames: Set<String> = ["暖男", "暧昧拉扯", "情场高手"]
        let retiredIDs = Set(copy.personas.filter { $0.isPreset && retiredPresetNames.contains($0.name) }.map { $0.id })
        if !retiredIDs.isEmpty {
            copy.personas.removeAll { retiredIDs.contains($0.id) }
            let fallback = copy.personas.first(where: { $0.name == "高情商" })?.id ?? copy.personas.first?.id
            if let current = copy.replySettings.defaultPersonaID, retiredIDs.contains(current) {
                copy.replySettings.defaultPersonaID = fallback
            }
            for index in copy.objects.indices {
                if let bound = copy.objects[index].personaID, retiredIDs.contains(bound) {
                    copy.objects[index].personaID = fallback
                }
            }
            changed = true
        }
        // 内置预设人设（高情商 / 成熟稳重 / 活跃气氛…）：旧配置自动补齐，可复用可修改
        let presets = AppConfig.presetPersonas()
        let legacyDescriptions: Set<String> = [
            "体贴、会接话、照顾对方感受，表达自然不生硬。",
            "轻松吐槽、偶尔玩梗、不油腻。"
        ]
        let seedsNeedInit = copy.presetSeedingVersion < 1
        if seedsNeedInit, hadPresetHistory {
            // 旧版本已经初始化过预设：这次缺失的预设说明用户删过，记成墓碑，不再补回
            for preset in presets where !copy.personas.contains(where: { $0.name == preset.name }) {
                if !copy.deletedPresetNames.contains(preset.name) {
                    copy.deletedPresetNames.append(preset.name)
                }
            }
        }
        for preset in presets {
            // 用户手动删过的预设不再自动补回
            if copy.deletedPresetNames.contains(preset.name) { continue }
            if let index = copy.personas.firstIndex(where: { $0.name == preset.name }) {
                var existing = copy.personas[index]
                var mutated = false
                if !existing.isPreset, existing.personaDescription.isEmpty || legacyDescriptions.contains(existing.personaDescription) || existing.role == "预设人设" {
                    existing.isPreset = true
                    existing.emoji = preset.emoji
                    existing.role = preset.role
                    existing.personaDescription = preset.personaDescription
                    if existing.exampleMessage.isEmpty { existing.exampleMessage = preset.exampleMessage }
                    mutated = true
                } else if existing.emoji == "💬", existing.isPreset {
                    existing.emoji = preset.emoji
                    mutated = true
                }
                if mutated {
                    copy.personas[index] = existing
                    changed = true
                }
            } else if seedsNeedInit {
                // 仅在首次初始化（旧配置升级）时补齐；之后缺失的预设视为用户已删除
                copy.personas.append(preset)
                changed = true
            }
        }
        if copy.presetSeedingVersion < 1 {
            copy.presetSeedingVersion = 1
            changed = true
        }
        if copy.replySettings.defaultPersonaID == nil {
            copy.replySettings.defaultPersonaID = copy.personas.first(where: { $0.name == "高情商" })?.id ?? copy.personas.first?.id
            changed = true
        }
        // 默认每次给多条候选（4 条）；UI 只能调 3...5，旧的 1 条值自动修回 4
        if copy.replySettings.resultCount < 3 {
            copy.replySettings.resultCount = 4
            changed = true
        }
        if copy.objects.isEmpty {
            copy.objects = [ObjectProfile(
                name: "对方",
                relation: copy.replySettings.relationship,
                intimacy: copy.replySettings.intimacy,
                personaID: copy.replySettings.defaultPersonaID
            )]
            changed = true
        }
        if copy.schemaVersion != 3 {
            copy.schemaVersion = 3
            changed = true
        }
        // 旧默认回复模板升级到 v3 文案
        if copy.promptTemplates.replyTemplate == PromptTemplates.legacyDefaultReplyTemplate
            || copy.promptTemplates.replyTemplate == PromptTemplates.v1DefaultReplyTemplate
            || copy.promptTemplates.replyTemplate.contains("{{mode_prompt}}") {
            copy.promptTemplates.replyTemplate = PromptTemplates.defaultReplyTemplate
            changed = true
        }
        for keyPath in [\PromptTemplates.system, \PromptTemplates.rewriteTemplate, \PromptTemplates.translationTemplate] {
            let value = copy.promptTemplates[keyPath: keyPath]
            if value.contains("{{mode_prompt}}") {
                copy.promptTemplates[keyPath: keyPath] = value.replacingOccurrences(of: "{{mode_prompt}}", with: "{{task_prompt}}")
                changed = true
            }
        }
        if changed {
            config = copy
        }
        // 选中的对象不存在了 → 回落到第一个
        if let id = selectedObjectID, !config.objects.contains(where: { $0.id == id }) {
            selectedObjectID = config.objects.first?.id
        }
    }
}

/// 键盘扩展把「已被系统加载过」和「当前是否已开启完全访问」写进 App Group，
/// 主 App 的引导页据此显示真实状态（系统没有公开 API 可查询）。
enum KeyboardStatus {
    static let addedKey = "jianpan.kb.added"
    static let fullAccessKey = "jianpan.kb.fullAccess"
    static let containerKey = "jianpan.kb.containerWritable"
    static let lastSeenKey = "jianpan.kb.lastSeen"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: ConfigStore.appGroupID) ?? .standard
    }

    static func report(fullAccess: Bool, containerWritable: Bool? = nil) {
        let d = defaults
        d.set(true, forKey: addedKey)
        d.set(fullAccess, forKey: fullAccessKey)
        if let w = containerWritable { d.set(w, forKey: containerKey) }
        d.set(Date().timeIntervalSince1970, forKey: lastSeenKey)
    }

    /// 键盘扩展至少被调起过一次，说明系统里已添加并启用
    static var isAdded: Bool {
        let d = defaults
        guard d.bool(forKey: addedKey) else { return false }
        // 30 天内有效，避免残留状态误导
        let last = d.double(forKey: lastSeenKey)
        return last == 0 || Date().timeIntervalSince1970 - last < 30 * 24 * 3600
    }

    /// 键盘扩展里系统 hasFullAccess 的原始值（TCC 是否授权）
    static var rawHasFullAccess: Bool {
        defaults.bool(forKey: fullAccessKey)
    }

    static var containerIsWritable: Bool {
        defaults.bool(forKey: containerKey)
    }

    /// 键盘实际是否被放行：TCC 授权或共享容器可写
    static var hasFullAccess: Bool {
        isAdded && (rawHasFullAccess || containerIsWritable)
    }
}
