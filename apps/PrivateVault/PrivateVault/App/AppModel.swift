import SwiftUI
import Combine

/// 一次导入的最终结果：入库的批次 + 失败的张数（含读取失败与解码失败）
struct ImportReport: Identifiable {
    let id = UUID()
    let batch: ImportBatch
    let failed: Int
}

/// 界面状态的唯一来源。所有耗时操作都 await 到 VaultStore（actor）里执行，
/// 主线程只负责渲染与动画。
@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable {
        case booting
        case needsSetup
        case locked
        case unlocked
    }

    @Published var phase: Phase = .booting
    @Published var index: VaultIndexDoc?
    @Published var hasPattern = false
    @Published var preferredUnlock: UnlockMethod = .password
    @Published var unlockedVia: UnlockMethod = .password

    @Published var busy: String?
    @Published var errorMessage: String?
    @Published var toast: String?

    @Published var importProgress: ImportProgress?
    @Published var exportProgress: Double?
    @Published var exportedURL: URL?

    @Published var lockoutRemaining: TimeInterval = 0
    @Published var privacyMask = false

    private let gate = LockoutGate()
    private var backgroundAt: Date?
    private var ticker: AnyCancellable?
    private let thumbCache = NSCache<NSString, UIImage>()

    // MARK: - 启动

    func bootstrap() async {
        await VaultStore.shared.cleanTempFiles()
        if VaultStore.vaultExists {
            hasPattern = VaultStore.headerOnDisk()?.slots.pattern != nil
            preferredUnlock = hasPattern ? AppSettings.preferredUnlock : .password
            phase = .locked
        } else {
            phase = .needsSetup
        }
        lockoutRemaining = gate.remaining()
    }

    func createVault(password: String) async -> Bool {
        do {
            try await VaultStore.shared.createVault(password: password)
            gate.reset()
            hasPattern = false
            unlockedVia = .password
            phase = .unlocked
            await refresh()
            return true
        } catch {
            errorMessage = describe(error)
            return false
        }
    }

    // MARK: - 解锁

    func unlock(password: String) async -> Bool {
        guard gate.remaining() <= 0 else {
            errorMessage = gate.hint
            return false
        }
        do {
            try await VaultStore.shared.unlock(password: password)
            gate.reset()
            lockoutRemaining = 0
            completeUnlock(via: .password)
            return true
        } catch {
            gate.registerFailure()
            lockoutRemaining = gate.remaining()
            errorMessage = describe(error)
            return false
        }
    }

    func unlock(pattern points: [Int]) async -> Bool {
        guard gate.remaining() <= 0 else {
            errorMessage = gate.hint
            return false
        }
        do {
            try await VaultStore.shared.unlock(pattern: points)
            gate.reset()
            lockoutRemaining = 0
            completeUnlock(via: .pattern)
            return true
        } catch {
            gate.registerFailure()
            lockoutRemaining = gate.remaining()
            errorMessage = describe(error)
            return false
        }
    }

    private func completeUnlock(via: UnlockMethod) {
        unlockedVia = via
        preferredUnlock = via
        hasPattern = VaultStore.headerOnDisk()?.slots.pattern != nil
        errorMessage = nil
        phase = .unlocked
        Task {
            _ = try? await VaultStore.shared.autoPurgeTrash()
            await refresh()
        }
    }

    func lock() {
        Task { await VaultStore.shared.lock() }
        thumbCache.removeAllObjects()
        index = nil
        phase = .locked
        unlockedVia = .password
        hasPattern = VaultStore.headerOnDisk()?.slots.pattern != nil
    }

    func handleScenePhase(_ newPhase: ScenePhase) {
        switch newPhase {
        case .inactive:
            privacyMask = true
        case .background:
            privacyMask = true
            if phase == .unlocked { backgroundAt = Date() }
        case .active:
            privacyMask = false
            if let t = backgroundAt, phase == .unlocked {
                let elapsed = Date().timeIntervalSince(t)
                if elapsed >= Double(AppSettings.autoLockSeconds) {
                    lock()
                }
            }
            backgroundAt = nil
        default:
            break
        }
    }

    // MARK: - 数据刷新

    func refresh() async {
        guard let idx = try? await VaultStore.shared.currentIndex() else { return }
        index = idx
    }

    var photos: [PhotoRecord] { index?.livePhotos ?? [] }
    var pendingCleanupCount: Int { index?.pendingCleanupCount ?? 0 }
    var trashedCount: Int { index?.trashedPhotos.count ?? 0 }
    var totalBytes: Int64 { index?.liveBytes ?? 0 }
    var categories: [VaultCategory] { index?.categories ?? [] }

    // MARK: - 图像

    func thumbnail(for id: String) async -> UIImage? {
        if let cached = thumbCache.object(forKey: id as NSString) { return cached }
        guard let data = try? await VaultStore.shared.thumbnailData(id: id),
              let img = UIImage(data: data) else { return nil }
        thumbCache.setObject(img, forKey: id as NSString, cost: data.count)
        return img
    }

    func fullImage(for id: String) async -> UIImage? {
        guard let data = try? await VaultStore.shared.fullImageData(id: id) else { return nil }
        return UIImage(data: data)
    }

    // MARK: - 导入

    func importPhotos(_ sources: [ImportSource]) async -> ImportReport? {
        guard !sources.isEmpty else { return nil }
        importProgress = ImportProgress(done: 0, total: sources.count, currentName: "")
        do {
            let result = try await VaultStore.shared.importPhotos(sources) { [weak self] p in
                Task { @MainActor in self?.importProgress = p }
            }
            importProgress = nil
            await refresh()
            return ImportReport(batch: result.batch, failed: result.failed)
        } catch {
            importProgress = nil
            errorMessage = describe(error)
            return nil
        }
    }

    // MARK: - 删除 / 恢复

    func delete(_ ids: [String]) async {
        do {
            try await VaultStore.shared.softDelete(ids)
            for id in ids { thumbCache.removeObject(forKey: id as NSString) }
            await refresh()
            toast = "已移入回收站"
        } catch { errorMessage = describe(error) }
    }

    func restore(_ ids: [String]) async {
        do {
            try await VaultStore.shared.restore(ids)
            await refresh()
            toast = "已恢复"
        } catch { errorMessage = describe(error) }
    }

    func purge(_ ids: [String]) async {
        do {
            try await VaultStore.shared.purge(ids)
            await refresh()
        } catch { errorMessage = describe(error) }
    }

    func emptyTrash() async {
        do {
            try await VaultStore.shared.emptyTrash()
            await refresh()
            toast = "回收站已清空"
        } catch { errorMessage = describe(error) }
    }

    // MARK: - 清理确认

    func confirmCleanup(batchID: String) async {
        do {
            try await VaultStore.shared.confirmCleanup(batchID: batchID)
            await refresh()
        } catch { errorMessage = describe(error) }
    }

    /// 一键把全部待清理批次标记为已删除。零权限下无法验证，只记录用户确认。
    func confirmAllCleanup() async {
        do {
            try await VaultStore.shared.confirmAllCleanup()
            await refresh()
            toast = "已全部标记，待清理已清空"
        } catch { errorMessage = describe(error) }
    }

    // MARK: - 图案 / 密码

    func setPattern(_ points: [Int], password: String) async -> Bool {
        do {
            try await VaultStore.shared.setPattern(points, password: password)
            hasPattern = true
            AppSettings.preferredUnlock = .pattern
            preferredUnlock = .pattern
            toast = "图案锁已启用"
            return true
        } catch {
            errorMessage = describe(error)
            return false
        }
    }

    func removePattern(password: String) async -> Bool {
        do {
            try await VaultStore.shared.removePattern(password: password)
            hasPattern = false
            AppSettings.preferredUnlock = .password
            preferredUnlock = .password
            toast = "图案锁已关闭"
            return true
        } catch {
            errorMessage = describe(error)
            return false
        }
    }

    func changePassword(current: String, new: String) async -> Bool {
        do {
            try await VaultStore.shared.changePassword(current: current, new: new)
            toast = "密码已更新"
            return true
        } catch {
            errorMessage = describe(error)
            return false
        }
    }

    func resetPassword(pattern points: [Int], new: String) async -> Bool {
        do {
            try await VaultStore.shared.resetPassword(pattern: points, new: new)
            toast = "密码已重设"
            return true
        } catch {
            errorMessage = describe(error)
            return false
        }
    }

    // MARK: - 分类

    func createCategory(_ name: String) async {
        do {
            _ = try await VaultStore.shared.createCategory(name: name)
            await refresh()
        } catch { errorMessage = describe(error) }
    }

    func deleteCategory(_ id: String) async {
        do {
            try await VaultStore.shared.deleteCategory(id: id)
            await refresh()
        } catch { errorMessage = describe(error) }
    }

    func assign(_ photoIDs: [String], to categoryID: String?) async {
        do {
            try await VaultStore.shared.assign(photoIDs, to: categoryID)
            await refresh()
            toast = "已归类"
        } catch { errorMessage = describe(error) }
    }

    // MARK: - 导出 / 恢复

    func exportBackup(password: String, categoryID: String?) async -> URL? {
        exportProgress = 0
        do {
            let url = try await VaultStore.shared.exportBackup(password: password, categoryID: categoryID) { [weak self] p in
                Task { @MainActor in self?.exportProgress = p }
            }
            exportProgress = nil
            exportedURL = url
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
            AppSettings.lastBackupAt = Date()
            AppSettings.lastBackupBytes = size
            return url
        } catch {
            exportProgress = nil
            errorMessage = describe(error)
            return nil
        }
    }

    func importBackup(url: URL, password: String) async -> (Int, Int)? {
        busy = "正在导入备份"
        defer { busy = nil }
        do {
            let r = try await VaultStore.shared.importBackup(at: url, password: password) { _ in }
            await refresh()
            return r
        } catch {
            errorMessage = describe(error)
            return nil
        }
    }

    // MARK: - 健康检查

    func healthCheck() async -> [HealthItem] {
        await VaultStore.shared.runHealthCheck()
    }

    func storageBreakdown() async -> (media: Int64, thumbs: Int64, other: Int64) {
        await VaultStore.shared.storageBreakdown()
    }

    func cleanTemp() async {
        await VaultStore.shared.cleanTempFiles()
        toast = "临时文件已清理"
    }

    // MARK: - 工具

    func describe(_ error: Error) -> String {
        if let v = error as? VaultError { return v.errorDescription ?? "操作失败" }
        return error.localizedDescription
    }

    func clearError() { errorMessage = nil }
    func clearToast() { toast = nil }
}
