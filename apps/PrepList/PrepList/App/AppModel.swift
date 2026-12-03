import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {

    @Published private(set) var doc: Doc
    @Published private(set) var ready = false
    @Published var toast: String?
    @Published var showWelcome = false
    @Published var busy = false

    private var saveTask: Task<Void, Never>?
    private var didSeed = false

    init() {
        doc = Doc()
    }

    // MARK: 派生值

    var dueDate: Date? { doc.dueDate }
    var birthDate: Date? { doc.birthDate }

    var momItems: [Item] { doc.items(of: .mom) }
    var babyItems: [Item] { doc.items(of: .baby) }

    var momPending: Int { doc.pendingCount(of: .mom) }
    var babyPending: Int { doc.pendingCount(of: .baby) }

    func progress(_ side: Side) -> Double {
        let total = doc.supplyCount(of: side)
        guard total > 0 else { return 0 }
        return Double(doc.boughtCount(of: side)) / Double(total)
    }

    func categories(_ side: Side) -> [Category] { doc.categories(of: side) }

    func categoryName(_ id: String) -> String {
        doc.category(id)?.name ?? "未分类"
    }

    // MARK: 启动

    func bootstrap() async {
        if let loaded = await Store.shared.load() {
            doc = loaded
        } else {
            // 首次启动：先给一份完整清单，预产期留空，进欢迎页再补
            doc = Seed.makeDoc(dueDate: nil)
            try? await Store.shared.save(doc)
        }
        didSeed = true

        if doc.dueDate == nil && doc.birthDate == nil {
            showWelcome = true
        }

        ready = true

        // 每天最多自动存一份，保留 7 份
        let made = await Store.shared.backup(doc)
        if made != nil {
            doc.lastBackupAt = Date()
            try? await Store.shared.save(doc)
        }
    }

    // MARK: 基础设置

    func setDueDate(_ date: Date?) {
        doc.dueDate = date
        touch()
    }

    func setBirthDate(_ date: Date?) {
        doc.birthDate = date
        touch()
    }

    func setHideBought(_ value: Bool) {
        doc.hideBoughtByDefault = value
        touch()
    }

    func setShowTips(_ value: Bool) {
        doc.showTips = value
        touch()
    }

    // MARK: 条目

    func add(_ item: Item) {
        doc.items.append(item)
        touch()
    }

    func update(_ item: Item) {
        guard let idx = doc.items.firstIndex(where: { $0.id == item.id }) else { return }
        var next = item
        next.updatedAt = Date()
        doc.items[idx] = next
        touch()
    }

    func toggleBought(_ item: Item) {
        guard let idx = doc.items.firstIndex(where: { $0.id == item.id }) else { return }
        doc.items[idx].isBought.toggle()
        doc.items[idx].boughtAt = doc.items[idx].isBought ? Date() : nil
        doc.items[idx].updatedAt = Date()
        touch()
    }

    func setBought(_ ids: Set<String>, bought: Bool) {
        guard !ids.isEmpty else { return }
        for i in doc.items.indices where ids.contains(doc.items[i].id) && doc.items[i].kind == .supply {
            doc.items[i].isBought = bought
            doc.items[i].boughtAt = bought ? Date() : nil
            doc.items[i].updatedAt = Date()
        }
        touch()
    }

    func delete(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        doc.items.removeAll { ids.contains($0.id) }
        touch()
    }

    func duplicate(_ item: Item) {
        var copy = item
        copy.id = UUID().uuidString
        copy.title = item.title + "（副本）"
        copy.isBought = false
        copy.boughtAt = nil
        copy.createdAt = Date()
        copy.updatedAt = Date()
        doc.items.append(copy)
        touch()
    }

    func bulkAdjust(days: Int, for ids: Set<String>) {
        for i in doc.items.indices where ids.contains(doc.items[i].id) {
            doc.items[i].offsetDays += days
        }
        touch()
    }

    // MARK: 分类

    func addCategory(name: String, side: Side, icon: String) {
        let order = (doc.categories(of: side).map(\.order).max() ?? 0) + 1
        let cat = Category(id: "c-\(UUID().uuidString.prefix(8))",
                           name: name, icon: icon, tintHex: side.accentHex,
                           side: side, order: order, isCustom: true)
        doc.categories.append(cat)
        touch()
    }

    func renameCategory(_ id: String, to name: String) {
        guard let idx = doc.categories.firstIndex(where: { $0.id == id }) else { return }
        doc.categories[idx].name = name
        touch()
    }

    func deleteCategory(_ id: String) {
        let side = doc.categories.first { $0.id == id }?.side
        doc.categories.removeAll { $0.id == id }
        if let side, let fallback = doc.categories(of: side).first?.id {
            for i in doc.items.indices where doc.items[i].categoryID == id {
                doc.items[i].categoryID = fallback
            }
        }
        touch()
    }

    func moveCategories(_ side: Side, from: IndexSet, to: Int) {
        var list = doc.categories(of: side)
        list.move(fromOffsets: from, toOffset: to)
        for (i, c) in list.enumerated() {
            if let idx = doc.categories.firstIndex(where: { $0.id == c.id }) {
                doc.categories[idx].order = i
            }
        }
        touch()
    }

    // MARK: 备份 / 恢复

    func backupNow() async {
        busy = true
        defer { busy = false }
        if await Store.shared.backup(doc, force: true) != nil {
            doc.lastBackupAt = Date()
            touch()
            toast = "已存一份备份"
        } else {
            toast = "备份失败，请检查存储空间"
        }
    }

    func restore(_ restored: Doc) async {
        // 覆盖前先留一份当前的，选错还能退回来
        _ = await Store.shared.backup(doc, force: true)
        var next = restored
        next.updatedAt = Date()
        doc = next
        try? await Store.shared.save(doc)
        toast = "已恢复备份"
    }

    func export(_ format: ExportFormat) async -> URL? {
        do {
            return try await Store.shared.export(doc, format: format)
        } catch {
            toast = "导出失败：\(error.localizedDescription)"
            return nil
        }
    }

    func importFrom(_ url: URL) async -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let incoming = try await Store.shared.decodeDoc(from: data)
            await restore(incoming)
            return true
        } catch {
            toast = "导入失败：\(error.localizedDescription)"
            return false
        }
    }

    func clearAll() async {
        _ = await Store.shared.backup(doc, force: true)
        await Store.shared.wipeData()
        doc = Doc(dueDate: doc.dueDate,
                  birthDate: doc.birthDate,
                  categories: Seed.categories(),
                  items: Seed.items())
        try? await Store.shared.save(doc)
        toast = "已清空，可从备份恢复"
    }

    // MARK: 落盘

    private func touch() {
        doc.updatedAt = Date()
        persist()
    }

    private func persist() {
        saveTask?.cancel()
        let snapshot = doc
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            try? await Store.shared.save(snapshot)
        }
    }

    func flush() async {
        saveTask?.cancel()
        try? await Store.shared.save(doc)
    }
}
