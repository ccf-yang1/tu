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
        if changed {
            config = copy
        }
    }
}
