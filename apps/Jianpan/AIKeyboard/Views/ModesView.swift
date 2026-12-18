import SwiftUI
import UIKit

struct ModesView: View {
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        List {
            Section {
                Text("“模式配置”= “帮我改/帮我回/翻译”里的模式按钮。预设只是初始值，可新增、修改、删除、排序；键盘固定展示前 4 个，超出收进“更多”。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("模式列表") {
                ForEach(store.config.modes) { mode in
                    NavigationLink(destination: ModeEditorView(modeID: mode.id)) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color(hex: mode.colorHex))
                                .frame(width: 10, height: 10)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(mode.name).font(.system(size: 15, weight: .semibold))
                                    if !mode.isEnabled {
                                        Text("隐藏")
                                            .font(.system(size: 10, weight: .semibold))
                                            .padding(.horizontal, 5).padding(.vertical, 2)
                                            .background(Color.gray.opacity(0.15))
                                            .foregroundStyle(.secondary)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(mode.prompt)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .onDelete(perform: deleteModes)
                .onMove(perform: moveModes)
                Button {
                    store.update { cfg in
                        let colors = ["#5B5CF0", "#30B15B", "#E08A1E", "#8A7CFF", "#E5484D"]
                        cfg.modes.append(ModeConfig(
                            name: "新模式",
                            prompt: "按你的要求改写这段文字，保留原意。",
                            outputRequirement: "只输出改写后的文本，不要解释或加引号。",
                            colorHex: colors[cfg.modes.count % colors.count],
                            isEnabled: true
                        ))
                    }
                } label: {
                    Label("新建模式", systemImage: "plus")
                }
            }

            Section {
                Button("恢复默认预设") {
                    store.update { cfg in
                        let defaults = AppConfig.makeDefault().modes
                        cfg.modes = defaults
                    }
                }
            }
        }
        .navigationTitle("模式配置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }

    private func deleteModes(at offsets: IndexSet) {
        store.update { cfg in
            cfg.modes.remove(atOffsets: offsets)
        }
    }

    private func moveModes(from source: IndexSet, to destination: Int) {
        store.update { cfg in
            cfg.modes.move(fromOffsets: source, toOffset: destination)
        }
    }
}

struct ModeEditorView: View {
    @EnvironmentObject var store: ConfigStore
    let modeID: UUID
    @State private var color: Color = .indigo

    var body: some View {
        Form {
            if let mode = store.config.modes.first(where: { $0.id == modeID }) {
                Section {
                    TextField("模式名称", text: store.modeStringBinding(id: modeID, \.name))
                    ColorPicker("标签颜色", selection: $color, supportsOpacity: false)
                        .onChange(of: color) { newValue in
                            store.update { cfg in
                                guard let index = cfg.modes.firstIndex(where: { $0.id == modeID }) else { return }
                                cfg.modes[index].colorHex = newValue.toHexString() ?? "#5B5CF0"
                            }
                        }
                }

                Section("处理指令（prompt）") {
                    TextEditor(text: store.modeStringBinding(id: modeID, \.prompt))
                        .font(.system(size: 13))
                        .frame(minHeight: 120)
                }

                Section("输出要求") {
                    TextEditor(text: store.modeStringBinding(id: modeID, \.outputRequirement))
                        .font(.system(size: 13))
                        .frame(minHeight: 70)
                }

                Section {
                    Toggle("在键盘里显示", isOn: store.modeBoolBinding(id: modeID, \.isEnabled))
                    Picker("绑定模型", selection: Binding(
                        get: { store.config.modes.first(where: { $0.id == modeID })?.modelID },
                        set: { newValue in
                            store.update { cfg in
                                guard let index = cfg.modes.firstIndex(where: { $0.id == modeID }) else { return }
                                cfg.modes[index].modelID = newValue
                            }
                        }
                    )) {
                        Text("跟随默认模型").tag(UUID?.none)
                        ForEach(store.config.models) { model in
                            Text(model.name).tag(Optional(model.id))
                        }
                    }
                }

                Section {
                    Button("删除这个模式", role: .destructive) {
                        store.update { cfg in
                            cfg.modes.removeAll(where: { $0.id == modeID })
                        }
                    }
                }
            } else {
                Text("模式已删除").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("编辑模式")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let mode = store.config.modes.first(where: { $0.id == modeID }) {
                color = Color(hex: mode.colorHex)
            }
        }
    }
}

extension Color {
    func toHexString() -> String? {
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    }
}
