import SwiftUI

/// v2：对象档案（“对谁聊”）。每个对象记住自己的关系 / 亲密度 / 默认人设。
struct ObjectsView: View {
    @EnvironmentObject var store: ConfigStore

    var body: some View {
        List {
            Section {
                Text("“对象”= 你对谁聊。关系、亲密度、默认人设按对象记住；键盘顶栏「对象 · 名字」可随时切换，切换后自动带出。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Section("对象列表") {
                ForEach(store.config.objects) { object in
                    NavigationLink(destination: ObjectEditorView(objectID: object.id)) {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(Color.indigo.opacity(0.14))
                                .frame(width: 34, height: 34)
                                .overlay {
                                    Text(String(object.name.prefix(1)))
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(Color.indigo)
                                }
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(object.name).font(.system(size: 15, weight: .semibold))
                                    if object.id == store.selectedObject.id {
                                        Text("当前")
                                            .font(.system(size: 10, weight: .bold))
                                            .padding(.horizontal, 5).padding(.vertical, 2)
                                            .background(Color.indigo.opacity(0.14))
                                            .foregroundStyle(Color.indigo)
                                            .clipShape(Capsule())
                                    }
                                }
                                Text(detailText(object))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .swipeActions(edge: .leading) {
                        Button("设为当前") {
                            store.selectObject(object.id)
                        }
                        .tint(.indigo)
                    }
                }
                .onDelete(perform: deleteObjects)

                Button {
                    addObject()
                } label: {
                    Label("新建对象", systemImage: "plus")
                }
            }
        }
        .navigationTitle("对象")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailText(_ object: ObjectProfile) -> String {
        var parts = [object.relation, "亲密度 \(Int((object.intimacy * 100).rounded()))%"]
        if !object.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(object.note)
        }
        return parts.joined(separator: " · ")
    }

    private func addObject() {
        var newID: UUID?
        store.update { cfg in
            let object = ObjectProfile(
                name: "新对象",
                relation: "朋友",
                intimacy: 0.6,
                note: "",
                personaID: cfg.replySettings.defaultPersonaID
            )
            newID = object.id
            cfg.objects.append(object)
        }
        if let newID {
            store.selectObject(newID)
        }
    }

    private func deleteObjects(at offsets: IndexSet) {
        store.update { cfg in
            guard cfg.objects.count - offsets.count >= 1 else { return }
            let removedIDs = offsets.compactMap { cfg.objects.indices.contains($0) ? cfg.objects[$0].id : nil }
            cfg.objects.remove(atOffsets: offsets)
            if let selected = store.selectedObjectID, removedIDs.contains(selected) {
                store.selectedObjectID = cfg.objects.first?.id
            }
        }
    }
}

struct ObjectEditorView: View {
    @EnvironmentObject var store: ConfigStore
    let objectID: UUID

    var body: some View {
        Form {
            if let object = store.config.objects.first(where: { $0.id == objectID }) {
                Section("基础") {
                    TextField("名字 / 备注名", text: binding(\.name))
                    TextField("一句备注", text: binding(\.note))
                }

                Section("关系") {
                    Picker("关系", selection: binding(\.relation)) {
                        ForEach(AppConfig.relationships, id: \.self) { item in
                            Text(item).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("亲密度")
                            Spacer()
                            Text("\(Int((object.intimacy * 100).rounded()))%").foregroundStyle(.secondary)
                        }
                        Slider(value: binding(\.intimacy), in: 0...1)
                    }
                }

                Section("默认人设") {
                    Picker("人设", selection: Binding(
                        get: { store.config.objects.first(where: { $0.id == objectID })?.personaID ?? store.config.replySettings.defaultPersonaID },
                        set: { newValue in
                            update { $0.personaID = newValue }
                        }
                    )) {
                        ForEach(store.config.personas) { persona in
                            Text(persona.name).tag(Optional(persona.id))
                        }
                    }
                    .pickerStyle(.menu)
                    Text("键盘里选中这个对象时，会自动切到它的默认人设。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button(store.selectedObject.id == objectID ? "已是当前对象" : "设为当前对象") {
                        store.selectObject(objectID)
                    }
                    .disabled(store.selectedObject.id == objectID)
                    if object.lastUsedAt > 0 {
                        Text("上次使用：\(timeText(object.lastUsedAt))")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button("删除这个对象", role: .destructive) {
                        store.update { cfg in
                            cfg.objects.removeAll(where: { $0.id == objectID })
                        }
                        if store.selectedObjectID == objectID {
                            store.selectedObjectID = store.config.objects.first?.id
                        }
                    }
                    .disabled(store.config.objects.count <= 1)
                }
            } else {
                Text("对象已删除").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("编辑对象")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(_ keyPath: WritableKeyPath<ObjectProfile, String>) -> Binding<String> {
        Binding(
            get: { store.config.objects.first(where: { $0.id == objectID })?[keyPath: keyPath] ?? "" },
            set: { value in update { $0[keyPath: keyPath] = value } }
        )
    }

    private func binding(_ keyPath: WritableKeyPath<ObjectProfile, Double>) -> Binding<Double> {
        Binding(
            get: { store.config.objects.first(where: { $0.id == objectID })?[keyPath: keyPath] ?? 0.6 },
            set: { value in update { $0[keyPath: keyPath] = value } }
        )
    }

    private func update(_ mutate: (inout ObjectProfile) -> Void) {
        store.update { cfg in
            guard let index = cfg.objects.firstIndex(where: { $0.id == objectID }) else { return }
            mutate(&cfg.objects[index])
        }
    }

    private func timeText(_ timestamp: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: timestamp))
    }
}
