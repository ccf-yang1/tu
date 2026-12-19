import SwiftUI

/// 合并后的「模型」页：模型列表（增删改 / 默认标记 / 连通性测试）＋ 模式绑定一览
struct ModelsView: View {
    @EnvironmentObject var store: ConfigStore
    @State private var testingIDs: Set<UUID> = []
    @State private var testResults: [UUID: TestResult] = [:]

    struct TestResult: Equatable {
        let ok: Bool
        let message: String
    }

    var body: some View {
        List {
            Section {
                ForEach(store.config.models) { model in
                    HStack(alignment: .top, spacing: 8) {
                        NavigationLink(destination: ModelEditorView(modelID: model.id)) {
                            modelInfo(model)
                        }
                        Button(testingIDs.contains(model.id) ? "测试中…" : "测试") {
                            test(model)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.borderless)
                        .disabled(testingIDs.contains(model.id))
                    }
                    .padding(.vertical, 2)
                }
                .onDelete(perform: deleteModels)

                Button {
                    addModel()
                } label: {
                    Label("添加模型", systemImage: "plus")
                }
            } footer: {
                Text("键盘与主 App 共用这份配置；API Key 只存在本机 App Group 共享容器。测试会发送一句短请求并显示耗时。")
            }

            Section("模式绑定") {
                ForEach(store.config.modes) { mode in
                    HStack(spacing: 8) {
                        Circle().fill(Color(hex: mode.colorHex)).frame(width: 8, height: 8)
                        Text(mode.name).font(.system(size: 14))
                        Text(mode.scope.title)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.12))
                            .clipShape(Capsule())
                        Spacer()
                        Text(modelName(for: mode) ?? "跟随默认")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("模型")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func modelInfo(_ model: APIModel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(model.name).font(.system(size: 15, weight: .semibold))
                if model.isDefault {
                    Text("默认")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.green.opacity(0.15))
                        .foregroundStyle(.green)
                        .clipShape(Capsule())
                }
                if testingIDs.contains(model.id) {
                    ProgressView().scaleEffect(0.7)
                }
            }
            Text("\(model.baseURL) · \(model.modelName)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if let result = testResults[model.id] {
                Text(result.message)
                    .font(.system(size: 11))
                    .foregroundStyle(result.ok ? .green : .red)
                    .lineLimit(2)
            }
        }
    }

    private func modelName(for mode: ModeConfig) -> String? {
        guard let id = mode.modelID else { return nil }
        return store.config.models.first(where: { $0.id == id })?.name
    }

    private func test(_ model: APIModel) {
        testingIDs.insert(model.id)
        testResults[model.id] = nil
        let started = Date()
        Task {
            do {
                let reply = try await APIClient.chat(
                    model: model,
                    messages: [ChatMessage(role: "user", content: "只回复：OK")],
                    timeout: min(max(5, store.config.general.timeoutSeconds), 15)
                )
                let ms = Int(Date().timeIntervalSince(started) * 1000)
                await MainActor.run {
                    testingIDs.remove(model.id)
                    testResults[model.id] = TestResult(ok: true, message: "连接成功 · \(ms)ms · \(reply.prefix(24))")
                }
            } catch {
                await MainActor.run {
                    testingIDs.remove(model.id)
                    testResults[model.id] = TestResult(ok: false, message: error.localizedDescription)
                }
            }
        }
    }

    private func addModel() {
        store.update { cfg in
            let model = APIModel(
                name: "新模型",
                baseURL: "https://api.example.com/v1",
                apiKey: "",
                modelName: "deepseek-chat",
                isDefault: cfg.models.isEmpty
            )
            cfg.models.append(model)
        }
    }

    private func deleteModels(at offsets: IndexSet) {
        store.update { cfg in
            let removed: [APIModel] = offsets.compactMap { cfg.models.indices.contains($0) ? cfg.models[$0] : nil }
            let wasDefault = removed.contains(where: { $0.isDefault })
            cfg.models.remove(atOffsets: offsets)
            if wasDefault, let first = cfg.models.indices.first {
                cfg.models[first].isDefault = true
            }
            let removedIDs = Set(removed.map { $0.id })
            for index in cfg.modes.indices where cfg.modes[index].modelID.map({ removedIDs.contains($0) }) == true {
                cfg.modes[index].modelID = nil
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
                Section("接口") {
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
                                if newValue == false,
                                   cfg.models.first(where: { $0.isDefault }) == nil,
                                   let index = cfg.models.firstIndex(where: { $0.id == modelID }) {
                                    cfg.models[index].isDefault = true
                                }
                            }
                        }
                    ))
                    Text("当前 Base URL：\(model.baseURL)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Section {
                    Button("删除这个模型", role: .destructive) {
                        store.update { cfg in
                            cfg.models.removeAll(where: { $0.id == modelID })
                            if cfg.models.first(where: { $0.isDefault }) == nil, !cfg.models.isEmpty {
                                cfg.models[0].isDefault = true
                            }
                            for index in cfg.modes.indices where cfg.modes[index].modelID == modelID {
                                cfg.modes[index].modelID = nil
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
