import SwiftUI

extension ConfigStore {
    func binding<T>(_ keyPath: WritableKeyPath<AppConfig, T>) -> Binding<T> {
        Binding(
            get: { self.config[keyPath: keyPath] },
            set: { value in
                self.update { $0[keyPath: keyPath] = value }
            }
        )
    }

    func templateBinding(_ keyPath: WritableKeyPath<PromptTemplates, String>) -> Binding<String> {
        Binding(
            get: { self.config.promptTemplates[keyPath: keyPath] },
            set: { value in
                self.update { $0.promptTemplates[keyPath: keyPath] = value }
            }
        )
    }

    func templateBoolBinding(_ keyPath: WritableKeyPath<PromptTemplates, Bool>) -> Binding<Bool> {
        Binding(
            get: { self.config.promptTemplates[keyPath: keyPath] },
            set: { value in
                self.update { $0.promptTemplates[keyPath: keyPath] = value }
            }
        )
    }

    func modelStringBinding(id: UUID, _ keyPath: WritableKeyPath<APIModel, String>) -> Binding<String> {
        Binding(
            get: {
                self.config.models.first(where: { $0.id == id })?[keyPath: keyPath] ?? ""
            },
            set: { value in
                self.update { cfg in
                    guard let index = cfg.models.firstIndex(where: { $0.id == id }) else { return }
                    cfg.models[index][keyPath: keyPath] = value
                }
            }
        )
    }

    func modeStringBinding(id: UUID, _ keyPath: WritableKeyPath<ModeConfig, String>) -> Binding<String> {
        Binding(
            get: {
                self.config.modes.first(where: { $0.id == id })?[keyPath: keyPath] ?? ""
            },
            set: { value in
                self.update { cfg in
                    guard let index = cfg.modes.firstIndex(where: { $0.id == id }) else { return }
                    cfg.modes[index][keyPath: keyPath] = value
                }
            }
        )
    }

    func modeBoolBinding(id: UUID, _ keyPath: WritableKeyPath<ModeConfig, Bool>) -> Binding<Bool> {
        Binding(
            get: {
                self.config.modes.first(where: { $0.id == id })?[keyPath: keyPath] ?? false
            },
            set: { value in
                self.update { cfg in
                    guard let index = cfg.modes.firstIndex(where: { $0.id == id }) else { return }
                    cfg.modes[index][keyPath: keyPath] = value
                }
            }
        )
    }

    func personaStringBinding(id: UUID, _ keyPath: WritableKeyPath<Persona, String>) -> Binding<String> {
        Binding(
            get: {
                self.config.personas.first(where: { $0.id == id })?[keyPath: keyPath] ?? ""
            },
            set: { value in
                self.update { cfg in
                    guard let index = cfg.personas.firstIndex(where: { $0.id == id }) else { return }
                    cfg.personas[index][keyPath: keyPath] = value
                }
            }
        )
    }

    func personaBoolBinding(id: UUID, _ keyPath: WritableKeyPath<Persona, Bool>) -> Binding<Bool> {
        Binding(
            get: {
                self.config.personas.first(where: { $0.id == id })?[keyPath: keyPath] ?? false
            },
            set: { value in
                self.update { cfg in
                    guard let index = cfg.personas.firstIndex(where: { $0.id == id }) else { return }
                    cfg.personas[index][keyPath: keyPath] = value
                }
            }
        )
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (91, 92, 240)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}
