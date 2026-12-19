import SwiftUI
import UIKit

struct ModesView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var scope: ModeScope = .reply

    var body: some View {
        List {
            Section {
                Picker("功能", selection: $scope) {
                    ForEach(ModeScope.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                Text("「模式」= 各功能下的场景芯片。键盘按所属功能展示，点 chip 即生成；可新增、修改、删除、排序。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("\(scope.title) 的场景") {
                if filteredModes.isEmpty {
                    Text("还没有场景，点下面新建")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                ForEach(filteredModes) { mode in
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
                    addMode()
                } label: {
                    Label("新建场景", systemImage: "plus")
                }
            }

            Section {
                Button("恢复默认场景（仅当前功能）") {
                    store.update { cfg in
                        let defaults: [ModeConfig]
                        switch scope {
                        case .reply: defaults = ModeDefaults.replyModes
                        case .rewrite: defaults = ModeDefaults.rewriteModes
                        case .translate: defaults = ModeDefaults.translateModes
                        }
                        cfg.modes.removeAll { $0.scope == scope }
                        cfg.modes.append(contentsOf: defaults)
                    }
                }
            }
        }
        .navigationTitle("模式")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }

    private var filteredModes: [ModeConfig] {
        store.config.modes.filter { $0.scope == scope }
    }

    private func addMode() {
        let colors = ["#5B5CF0", "#30B15B", "#E08A1E", "#8A7CFF", "#E5484D", "#2AA9A0"]
        store.update { cfg in
            let outputRequirement: String
            switch scope {
            case .reply: outputRequirement = "每条回复可直接发送，口语自然，不要引号、编号或解释。"
            case .rewrite: outputRequirement = "只输出改写后的文本，不要解释或加引号。"
            case .translate: outputRequirement = "只输出译文，不要解释，不要加引号。"
            }
            let prompt: String
            switch scope {
            case .reply: prompt = "按你的要求，结合上下文生成自然、可直接发送的回复。"
            case .rewrite: prompt = "按你的要求改写这段文字，保留原意。"
            case .translate: prompt = "把原文翻译成目标语言，通顺自然。"
            }
            cfg.modes.append(ModeConfig(
                name: "新场景",
                prompt: prompt,
                outputRequirement: outputRequirement,
                colorHex: colors[cfg.modes.count % colors.count],
                isEnabled: true,
                scope: scope
            ))
        }
    }

    private func deleteModes(at offsets: IndexSet) {
        let ids = offsets.compactMap { filteredModes.indices.contains($0) ? filteredModes[$0].id : nil }
        store.update { cfg in
            cfg.modes.removeAll { ids.contains($0.id) }
        }
    }

    private func moveModes(from source: IndexSet, to destination: Int) {
        let current = filteredModes
        var orderedIDs = current.map { $0.id }
        orderedIDs.move(fromOffsets: source, toOffset: destination)
        store.update { cfg in
            var reordered: [ModeConfig] = []
            for id in orderedIDs {
                if let matched = cfg.modes.first(where: { $0.id == id }) {
                    reordered.append(matched)
                }
            }
            var iterator = reordered.makeIterator()
            cfg.modes = cfg.modes.map { item in
                if item.scope == scope {
                    return iterator.next() ?? item
                }
                return item
            }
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
                Section("所属功能") {
                    Picker("功能", selection: Binding(
                        get: { store.config.modes.first(where: { $0.id == modeID })?.scope ?? .rewrite },
                        set: { newValue in
                            store.update { cfg in
                                guard let index = cfg.modes.firstIndex(where: { $0.id == modeID }) else { return }
                                cfg.modes[index].scope = newValue
                            }
                        }
                    )) {
                        ForEach(ModeScope.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("基础") {
                    TextField("场景名称", text: store.modeStringBinding(id: modeID, \.name))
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
                        .frame(minHeight: 110)
                }

                Section("输出要求") {
                    TextEditor(text: store.modeStringBinding(id: modeID, \.outputRequirement))
                        .font(.system(size: 13))
                        .frame(minHeight: 60)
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
                    Button("删除这个场景", role: .destructive) {
                        store.update { cfg in
                            cfg.modes.removeAll(where: { $0.id == modeID })
                        }
                    }
                }
            } else {
                Text("场景已删除").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("编辑场景")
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
