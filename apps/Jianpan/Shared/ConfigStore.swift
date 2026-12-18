import Foundation
import Combine

final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()
    static let appGroupID = "group.com.jianpan.app"
    static let storageKey = "jianpan.appconfig.v1"

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    @Published var config: AppConfig {
        didSet { save() }
    }

    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? (UserDefaults(suiteName: ConfigStore.appGroupID) ?? .standard)
        if let data = self.defaults.data(forKey: ConfigStore.storageKey),
           let decoded = try? JSONDecoder().decode(AppConfig.self, from: data) {
            self.config = decoded
        } else {
            self.config = AppConfig.makeDefault()
            save()
        }
        normalizeIfNeeded()
    }

    func save() {
        guard let data = try? encoder.encode(config) else { return }
        defaults.set(data, forKey: ConfigStore.storageKey)
    }

    func reload() {
        if let data = defaults.data(forKey: ConfigStore.storageKey),
           let decoded = try? decoder.decode(AppConfig.self, from: data) {
            config = decoded
        }
    }

    func update(_ mutate: (inout AppConfig) -> Void) {
        var copy = config
        mutate(&copy)
        config = copy
    }

    func resetToDefaults() {
        config = AppConfig.makeDefault()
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
        if copy.modes.isEmpty {
            copy.modes = AppConfig.makeDefault().modes
            changed = true
        }
        if copy.personas.isEmpty {
            copy.personas = AppConfig.makeDefault().personas
            changed = true
        }
        if copy.replySettings.defaultPersonaID == nil {
            copy.replySettings.defaultPersonaID = copy.personas.first?.id
            changed = true
        }
        if copy.promptTemplates.replyTemplate == PromptTemplates.legacyDefaultReplyTemplate {
            copy.promptTemplates.replyTemplate = PromptTemplates.defaultReplyTemplate
            changed = true
        }
        if changed {
            config = copy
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
