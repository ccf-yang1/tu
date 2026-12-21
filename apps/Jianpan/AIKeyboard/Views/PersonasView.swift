import SwiftUI

struct PersonasView: View {
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        List {
            Section {
                Text("“人设”= 说话人的身份与风格。键盘 AI 面板下方就是这些人设卡片：点哪个人设，就用哪个人设直接生成；可单独绑定模型；预设人设可直接修改，也可以复制成自己的再改。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("人设列表") {
                ForEach(store.config.personas) { persona in
                    NavigationLink(destination: PersonaEditorView(personaID: persona.id)) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color.accentColor.opacity(0.14))
                                .frame(width: 34, height: 34)
                                .overlay {
                                    Text(persona.emoji.isEmpty ? String(persona.name.prefix(1)) : persona.emoji)
                                        .font(.system(size: 16, weight: .semibold))
                                }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(persona.name).font(.system(size: 15, weight: .semibold))
                                    if persona.isPreset {
                                        Text("预设")
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(.horizontal, 5).padding(.vertical, 2)
                                            .background(Color.green.opacity(0.14))
                                            .foregroundStyle(Color.green)
                                            .clipShape(Capsule())
                                    }
                                    if persona.id == store.config.replySettings.defaultPersonaID {
                                        Text("默认")
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(.horizontal, 5).padding(.vertical, 2)
                                            .background(Color.accentColor.opacity(0.14))
                                            .foregroundStyle(Color.accentColor)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(persona.personaDescription)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .onDelete(perform: deletePersonas)
                Button {
                    store.update { cfg in
                        cfg.personas.append(Persona(
                            name: "新人设",
                            role: "自定义",
                            personaDescription: "直接、自然、短句为主。",
                            exampleMessage: ""
                        ))
                    }
                } label: {
                    Label("新建人设", systemImage: "plus")
                }
                Menu {
                    ForEach(AppConfig.presetPersonas()) { preset in
                        Button("\(preset.emoji) \(preset.name) 同款") {
                            store.update { cfg in
                                cfg.personas.append(Persona(
                                    name: "\(preset.name) 副本",
                                    role: preset.role,
                                    personaDescription: preset.personaDescription,
                                    exampleMessage: preset.exampleMessage,
                                    emoji: preset.emoji,
                                    isPreset: false
                                ))
                            }
                        }
                    }
                } label: {
                    Label("从预设复制人设", systemImage: "square.on.square")
                }
            }

            Section {
                Button("恢复默认人设") {
                    store.update { cfg in
                        let defaults = AppConfig.makeDefault().personas
                        cfg.personas = defaults
                        cfg.deletedPresetNames = []
                        cfg.replySettings.defaultPersonaID = defaults.first?.id
                    }
                }
            }
        }
        .navigationTitle("人设管理")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func deletePersonas(at offsets: IndexSet) {
        store.update { cfg in
            let removedIDs: [UUID] = offsets.compactMap { cfg.personas.indices.contains($0) ? cfg.personas[$0].id : nil }
            let removedPresets = offsets.compactMap { cfg.personas.indices.contains($0) ? cfg.personas[$0] : nil }
                .filter { $0.isPreset }
                .map { $0.name }
            for name in removedPresets where !cfg.deletedPresetNames.contains(name) {
                cfg.deletedPresetNames.append(name)
            }
            cfg.personas.remove(atOffsets: offsets)
            if let defaultID = cfg.replySettings.defaultPersonaID, removedIDs.contains(defaultID) {
                cfg.replySettings.defaultPersonaID = cfg.personas.first?.id
            }
        }
    }
}

struct PersonaEditorView: View {
    @EnvironmentObject var store: ConfigStore
    let personaID: UUID

    var body: some View {
        Form {
            if let persona = store.config.personas.first(where: { $0.id == personaID }) {
                Section("基础") {
                    TextField("名称", text: store.personaStringBinding(id: personaID, \.name))
                    TextField("图标 Emoji", text: store.personaStringBinding(id: personaID, \.emoji))
                    TextField("角色定位", text: store.personaStringBinding(id: personaID, \.role))
                    TextField("示例消息（可选）", text: store.personaStringBinding(id: personaID, \.exampleMessage))
                }

                Section("性格与说话习惯") {
                    TextEditor(text: store.personaStringBinding(id: personaID, \.personaDescription))
                        .font(.system(size: 13))
                        .frame(minHeight: 110)
                }

                Section("模型") {
                    Picker("使用模型", selection: modelBinding) {
                        Text("跟随默认模型").tag(Optional<UUID>.none)
                        ForEach(store.config.models) { model in
                            Text(model.name).tag(Optional(model.id))
                        }
                    }
                }

                Section {
                    Toggle("在键盘里显示", isOn: store.personaBoolBinding(id: personaID, \.isEnabled))
                    Button("设为默认人设") {
                        store.update { cfg in
                            cfg.replySettings.defaultPersonaID = personaID
                        }
                    }
                }

                Section {
                    Button("删除人设", role: .destructive) {
                        store.update { cfg in
                            if let removed = cfg.personas.first(where: { $0.id == personaID }), removed.isPreset,
                               !cfg.deletedPresetNames.contains(removed.name) {
                                cfg.deletedPresetNames.append(removed.name)
                            }
                            cfg.personas.removeAll(where: { $0.id == personaID })
                            if cfg.replySettings.defaultPersonaID == personaID {
                                cfg.replySettings.defaultPersonaID = cfg.personas.first?.id
                            }
                        }
                    }
                    .disabled(store.config.personas.count <= 1)
                }
            } else {
                Text("人设已删除").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("编辑人设")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var modelBinding: Binding<UUID?> {
        Binding(
            get: {
                store.config.personas.first(where: { $0.id == personaID })?.modelID
            },
            set: { newValue in
                store.update { cfg in
                    guard let index = cfg.personas.firstIndex(where: { $0.id == personaID }) else { return }
                    cfg.personas[index].modelID = newValue
                }
            }
        )
    }
}
