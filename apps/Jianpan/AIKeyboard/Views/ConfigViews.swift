import SwiftUI

struct APIConfigView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var isTesting = false
    @State private var testMessage: String?
    @State private var testSucceeded = false

    var body: some View {
        Form {
            Section("默认模型接口") {
                TextField("配置名称", text: defaultModelBinding(\.name))
                TextField("Base URL", text: defaultModelBinding(\.baseURL))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("API Key", text: defaultModelBinding(\.apiKey))
                TextField("模型名", text: defaultModelBinding(\.modelName))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("连通性测试").font(.system(size: 15, weight: .semibold))
                        Text("发送一句短请求验证配置").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isTesting {
                        ProgressView()
                    }
                }
                Button("测试连接") { testConnection() }
                    .disabled(isTesting)
                if let testMessage {
                    Text(testMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(testSucceeded ? .green : .red)
                }
            } footer: {
                Text("API Key 仅保存在本机共享容器，只有主 App 和键盘扩展可读。")
            }

            Section("请求设置") {
                Stepper(value: store.binding(\.general.maxInputChars), in: 500...4000, step: 100) {
                    HStack {
                        Text("最大读取字数")
                        Spacer()
                        Text("\(store.config.general.maxInputChars) 字").foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("请求超时")
                        Spacer()
                        Text("\(Int(store.config.general.timeoutSeconds)) 秒").foregroundStyle(.secondary)
                    }
                    Slider(value: store.binding(\.general.timeoutSeconds), in: 5...30, step: 1)
                }
            }

            Section {
                Button("保存", action: { store.save() })
            }
        }
        .navigationTitle("API 配置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func defaultModelBinding(_ keyPath: WritableKeyPath<APIModel, String>) -> Binding<String> {
        let targetIndex = store.config.models.firstIndex(where: { $0.isDefault }) ?? 0
        return Binding(
            get: {
                guard store.config.models.indices.contains(targetIndex) else { return "" }
                return store.config.models[targetIndex][keyPath: keyPath]
            },
            set: { value in
                store.update { cfg in
                    let index = cfg.models.firstIndex(where: { $0.isDefault }) ?? 0
                    guard cfg.models.indices.contains(index) else { return }
                    cfg.models[index][keyPath: keyPath] = value
                }
            }
        )
    }

    private func testConnection() {
        guard let model = store.config.defaultModel() else {
            testMessage = "没有可用的模型配置"
            testSucceeded = false
            return
        }
        isTesting = true
        testMessage = nil
        Task {
            do {
                let reply = try await APIClient.chat(
                    model: model,
                    messages: [ChatMessage(role: "user", content: "只回复：OK")],
                    timeout: min(store.config.general.timeoutSeconds, 15)
                )
                DispatchQueue.main.async {
                    isTesting = false
                    testSucceeded = true
                    testMessage = "连接成功：\(reply.prefix(40))"
                }
            } catch {
                DispatchQueue.main.async {
                    isTesting = false
                    testSucceeded = false
                    testMessage = error.localizedDescription
                }
            }
        }
    }
}

struct ModelConfigView: View {
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        List {
            Section("模型列表") {
                ForEach(store.config.models) { model in
                    NavigationLink(destination: ModelEditorView(modelID: model.id)) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(model.name).font(.system(size: 15, weight: .semibold))
                                if model.isDefault {
                                    Text("默认")
                                        .font(.system(size: 10, weight: .bold))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Color.green.opacity(0.15))
                                        .foregroundStyle(.green)
                                        .clipShape(Capsule())
                                }
                            }
                            Text("\(model.baseURL) · \(model.modelName)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .onDelete(perform: deleteModels)
                Button {
                    store.update { cfg in
                        cfg.models.append(APIModel(
                            name: "新模型",
                            baseURL: "https://api.example.com/v1",
                            apiKey: "",
                            modelName: "deepseek-chat",
                            isDefault: cfg.models.isEmpty
                        ))
                    }
                } label: {
                    Label("添加模型", systemImage: "plus")
                }
            }

            Section("模式绑定") {
                ForEach(store.config.modes) { mode in
                    HStack {
                        Circle().fill(Color(hex: mode.colorHex)).frame(width: 8, height: 8)
                        Text(mode.name)
                        Spacer()
                        Text(modelName(for: mode) ?? "跟随默认")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("模型配置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func modelName(for mode: ModeConfig) -> String? {
        guard let id = mode.modelID else { return nil }
        return store.config.models.first(where: { $0.id == id })?.name
    }

    private func deleteModels(at offsets: IndexSet) {
        store.update { cfg in
            let removed: [APIModel] = offsets.compactMap { cfg.models.indices.contains($0) ? cfg.models[$0] : nil }
            let wasDefault = removed.contains(where: { $0.isDefault })
            cfg.models.remove(atOffsets: offsets)
            if wasDefault, let first = cfg.models.indices.first {
                cfg.models[first].isDefault = true
            }
        }
    }
}

struct ModelEditorView: View {
    @EnvironmentObject var store: ConfigStore
    let modelID: UUID

    var body: some View {
        Form {
            if let model = store.config.models.first(where: { $0.id == modelID }) {
                Section {
                    TextField("配置名称", text: store.modelStringBinding(id: modelID, \.name))
                    TextField("Base URL", text: store.modelStringBinding(id: modelID, \.baseURL))
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API Key", text: store.modelStringBinding(id: modelID, \.apiKey))
                    TextField("模型名", text: store.modelStringBinding(id: modelID, \.modelName))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Toggle("设为默认模型", isOn: Binding(
                        get: { store.config.models.first(where: { $0.id == modelID })?.isDefault ?? false },
                        set: { newValue in
                            store.update { cfg in
                                for index in cfg.models.indices {
                                    cfg.models[index].isDefault = (cfg.models[index].id == modelID && newValue)
                                }
                                if newValue == false, cfg.models.first(where: { $0.id == modelID }) != nil,
                                   cfg.models.first(where: { $0.isDefault }) == nil,
                                   let index = cfg.models.firstIndex(where: { $0.id == modelID }) {
                                    cfg.models[index].isDefault = true
                                }
                            }
                        }
                    ))
                }
                Section {
                    Button("删除这个模型", role: .destructive) {
                        store.update { cfg in
                            cfg.models.removeAll(where: { $0.id == modelID })
                            if cfg.models.first(where: { $0.isDefault }) == nil, !cfg.models.isEmpty {
                                cfg.models[0].isDefault = true
                            }
                        }
                    }
                    .disabled(store.config.models.count <= 1)
                }
            } else {
                Text("模型已删除")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("编辑模型")
        .navigationBarTitleDisplayMode(.inline)
    }
}
