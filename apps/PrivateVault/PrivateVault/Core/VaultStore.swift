import Foundation
import CryptoKit
import UIKit

// MARK: - 传输结构

struct ImportSource: Sendable {
    let url: URL          // 系统选择器给的临时文件，导入后立即删除
    let name: String
}

struct ImportProgress: Sendable {
    var done: Int
    var total: Int
    var currentName: String
}

struct HealthItem: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let ok: Bool
    let detail: String
}

// MARK: - 保险库

/// 所有加解密与磁盘读写的唯一入口。
/// 用 actor 保证串行：导入 18 张图时，不会有第二个写操作插进来把索引写坏。
actor VaultStore {
    static let shared = VaultStore()

    private let fm = FileManager.default

    static var rootURL: URL {
        URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Documents/Vault", isDirectory: true)
    }

    private var root: URL { Self.rootURL }
    private var headerURL: URL { root.appendingPathComponent("header.json") }
    private var indexURL: URL { root.appendingPathComponent("index.pvlt") }
    private var mediaDir: URL { root.appendingPathComponent("media", isDirectory: true) }
    private var thumbDir: URL { root.appendingPathComponent("thumbs", isDirectory: true) }
    private var tempDir: URL { root.appendingPathComponent("tmp", isDirectory: true) }

    private var dek: SymmetricKey?
    private var doc: VaultHeaderDoc?
    private var index: VaultIndexDoc?

    // MARK: - 状态

    static func headerOnDisk() -> VaultHeaderDoc? {
        guard let data = try? Data(contentsOf: rootURL.appendingPathComponent("header.json")) else { return nil }
        return try? JSONDecoder().decode(VaultHeaderDoc.self, from: data)
    }

    static var vaultExists: Bool {
        FileManager.default.fileExists(atPath: rootURL.appendingPathComponent("header.json").path)
    }

    var isUnlocked: Bool { dek != nil }

    func currentIndex() throws -> VaultIndexDoc {
        guard let index else { throw VaultError.locked }
        return index
    }

    // MARK: - 目录

    private func prepareDirectories() throws {
        for d in [root, mediaDir, thumbDir, tempDir] {
            try fm.createDirectory(at: d, withIntermediateDirectories: true,
                                   attributes: [.protectionKey: FileProtectionType.complete])
            fm.markExcludedFromBackup(d)
        }
    }

    private func writeHeader(_ d: VaultHeaderDoc) throws {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(d)
        let tmp = headerURL.appendingPathExtension("tmp")
        try data.write(to: tmp, options: .completeFileProtection)
        _ = try? fm.replaceItemAt(headerURL, withItemAt: tmp)
        if !fm.fileExists(atPath: headerURL.path) { try fm.moveItem(at: tmp, to: headerURL) }
    }

    private func loadHeader() throws -> VaultHeaderDoc {
        guard let data = try? Data(contentsOf: headerURL),
              let d = try? JSONDecoder().decode(VaultHeaderDoc.self, from: data) else {
            throw VaultError.vaultNotCreated
        }
        guard d.format <= VaultHeaderDoc.currentFormat else {
            throw VaultError.corrupted
        }
        return d
    }

    // MARK: - 创建 / 解锁

    func createVault(password: String) throws {
        if Self.vaultExists { throw VaultError.vaultAlreadyExists }
        if let e = PasswordPolicy.validate(password) { throw e }

        try prepareDirectories()
        let vaultID = UUID().uuidString
        let key = VaultKeys.makeDEK()
        let slot = try VaultKeys.makePasswordSlot(password: password, dek: key, vaultID: vaultID)
        let d = VaultHeaderDoc(
            format: VaultHeaderDoc.currentFormat,
            vaultID: vaultID,
            createdAt: Date().timeIntervalSince1970,
            slots: .init(password: slot, pattern: nil)
        )
        try writeHeader(d)

        self.doc = d
        self.dek = key
        let empty = VaultIndexDoc()
        try saveIndex(empty)
        self.index = empty
    }

    func unlock(password: String) throws {
        let d = try loadHeader()
        let kek = try VaultKeys.passwordKEK(password: password, slot: d.slots.password, vaultID: d.vaultID)
        let key = try VaultKeys.unwrap(d.slots.password.wrapped, kek: kek, vaultID: d.vaultID, slotName: "password")
        try finishUnlock(doc: d, key: key)
    }

    func unlock(pattern points: [Int]) throws {
        let d = try loadHeader()
        guard let slot = d.slots.pattern, slot.boundToDevice else {
            throw VaultError.notFound
        }
        guard let seed = KeychainStore.deviceSeed() else {
            // 换机 / 重装 / 钥匙串被清 —— 图案锁在本机已不可用
            throw VaultError.ioFailed("这台设备上没有图案锁的密钥（可能重装过），请用密码解锁")
        }
        let kek = try VaultKeys.patternKEK(points: points, slot: slot, vaultID: d.vaultID, deviceSeed: seed)
        let key = try VaultKeys.unwrap(slot.wrapped, kek: kek, vaultID: d.vaultID, slotName: "pattern")
        try finishUnlock(doc: d, key: key)
    }

    private func finishUnlock(doc d: VaultHeaderDoc, key: SymmetricKey) throws {
        try prepareDirectories()
        self.doc = d
        self.dek = key
        do {
            try loadIndex()
        } catch {
            self.dek = nil
            self.doc = nil
            throw error
        }
    }

    func lock() {
        dek = nil
        index = nil
        doc = nil
    }

    // MARK: - 图案锁管理

    /// 添加或替换图案。必须先用密码授权 —— 密码始终是最高权限。
    func setPattern(_ points: [Int], password: String) throws {
        guard dek != nil else { throw VaultError.locked }
        if let e = PatternCode.validate(points) { throw e }

        var d = try loadHeader()
        let kek = try VaultKeys.passwordKEK(password: password, slot: d.slots.password, vaultID: d.vaultID)
        let key = try VaultKeys.unwrap(d.slots.password.wrapped, kek: kek, vaultID: d.vaultID, slotName: "password")

        let seed = try KeychainStore.ensureDeviceSeed()
        let slot = try VaultKeys.makePatternSlot(points: points, dek: key, vaultID: d.vaultID, deviceSeed: seed)
        d.slots.pattern = slot
        try writeHeader(d)
        self.doc = d
        self.dek = key
    }

    func removePattern(password: String) throws {
        var d = try loadHeader()
        let kek = try VaultKeys.passwordKEK(password: password, slot: d.slots.password, vaultID: d.vaultID)
        _ = try VaultKeys.unwrap(d.slots.password.wrapped, kek: kek, vaultID: d.vaultID, slotName: "password")
        d.slots.pattern = nil
        try writeHeader(d)
        self.doc = d
    }

    func changePassword(current: String, new: String) throws {
        if let e = PasswordPolicy.validate(new) { throw e }

        var d = try loadHeader()
        let kek = try VaultKeys.passwordKEK(password: current, slot: d.slots.password, vaultID: d.vaultID)
        let key = try VaultKeys.unwrap(d.slots.password.wrapped, kek: kek, vaultID: d.vaultID, slotName: "password")

        // 只重新包裹 DEK，不重加密任何一张照片。5000 张也是毫秒级。
        let slot = try VaultKeys.makePasswordSlot(password: new, dek: key, vaultID: d.vaultID)
        d.slots.password = slot
        try writeHeader(d)
        self.doc = d
        self.dek = key
        // 图案槽无需改动：它包裹的仍是同一把 DEK，解开后拿到的还是这把新 key 对应的数据
    }

    /// 忘记密码但还记得图案时的唯一出路。
    /// 用图案解出 DEK，再用这把 DEK 重新包裹一个新密码槽 —— 照片一张都不用重加密。
    func resetPassword(pattern points: [Int], new: String) throws {
        if let e = PasswordPolicy.validate(new) { throw e }

        var d = try loadHeader()
        guard let pslot = d.slots.pattern, pslot.boundToDevice else { throw VaultError.notFound }
        guard let seed = KeychainStore.deviceSeed() else { throw VaultError.notFound }

        let kek = try VaultKeys.patternKEK(points: points, slot: pslot, vaultID: d.vaultID, deviceSeed: seed)
        let key = try VaultKeys.unwrap(pslot.wrapped, kek: kek, vaultID: d.vaultID, slotName: "pattern")

        let slot = try VaultKeys.makePasswordSlot(password: new, dek: key, vaultID: d.vaultID)
        d.slots.password = slot
        try writeHeader(d)
        self.doc = d
        self.dek = key
    }

    // MARK: - 索引读写

    private func loadIndex() throws {
        guard let dek else { throw VaultError.locked }
        guard fm.fileExists(atPath: indexURL.path) else {
            index = VaultIndexDoc()
            return
        }
        let data = try ContainerFile.openData(at: indexURL, dek: dek)
        index = try JSONDecoder().decode(VaultIndexDoc.self, from: data)
    }

    private func saveIndex(_ idx: VaultIndexDoc) throws {
        guard let dek else { throw VaultError.locked }
        let data = try JSONEncoder().encode(idx)
        try ContainerFile.seal(data: data, to: indexURL, dek: dek)
    }

    private func commit(_ idx: VaultIndexDoc) throws {
        try saveIndex(idx)
        index = idx
    }

    // MARK: - 导入

    /// 单张失败不会拖垮整批：能读几张就入库几张，失败数一起返回给界面提示。
    /// 只有「全军覆没」时才抛错，让用户看到明确原因。
    func importPhotos(_ sources: [ImportSource],
                      progress: @Sendable (ImportProgress) -> Void) throws -> (batch: ImportBatch, failed: Int) {
        guard let dek, let idx = index else { throw VaultError.locked }
        guard !sources.isEmpty else { throw VaultError.notFound }

        var needed: Int64 = 0
        for s in sources {
            let attrs = try? fm.attributesOfItem(atPath: s.url.path)
            needed += (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        }
        try DiskSpace.ensure(needed: needed)

        let batchID = UUID().uuidString
        var writtenPaths: [String] = []
        var records: [PhotoRecord] = []
        var failed = 0

        do {
            for (i, s) in sources.enumerated() {
                let id = UUID().uuidString
                let mediaURL = mediaDir.appendingPathComponent("\(id).pvlt")
                let thumbURL = thumbDir.appendingPathComponent("\(id).pvlt")

                do {
                    let thumb = try Thumbnailer.make(from: s.url)

                    try ContainerFile.seal(fileAt: s.url, to: mediaURL, dek: dek)
                    try ContainerFile.seal(data: thumb.jpeg, to: thumbURL, dek: dek)
                    writtenPaths.append(mediaURL.path)
                    writtenPaths.append(thumbURL.path)

                    let attrs = try? fm.attributesOfItem(atPath: s.url.path)
                    let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0

                    records.append(PhotoRecord(
                        id: id, byteSize: size,
                        pixelWidth: thumb.pixelWidth, pixelHeight: thumb.pixelHeight,
                        importedAt: Date(), batchID: batchID, categoryID: nil,
                        deletedAt: nil, originalName: s.name
                    ))
                } catch {
                    // 这一张坏了就跳过，别让其余照片白导一遍
                    failed += 1
                    try? fm.removeItem(at: mediaURL)
                    try? fm.removeItem(at: thumbURL)
                }

                // 系统给我们的明文副本，用完立刻抹掉，不留窗口
                try? fm.removeItem(at: s.url)

                progress(ImportProgress(done: i + 1, total: sources.count, currentName: s.name))
            }

            guard !records.isEmpty else {
                throw VaultError.ioFailed("所选的 \(sources.count) 张照片都无法识别，可能尚未从 iCloud 下载完成")
            }

            let batch = ImportBatch(id: batchID, createdAt: Date(), count: records.count,
                                    cleanupConfirmed: false, cleanupConfirmedAt: nil)
            var newIndex = idx
            newIndex.photos.append(contentsOf: records)
            newIndex.batches.append(batch)
            newIndex.updatedAt = Date()
            try commit(newIndex)
            return (batch, failed)
        } catch {
            // 索引写入失败才整批回滚：宁可一张都不入库，也不要留下半批
            for p in writtenPaths { try? fm.removeItem(atPath: p) }
            throw error
        }
    }

    // MARK: - 读取

    func thumbnailData(id: String) throws -> Data {
        guard let dek else { throw VaultError.locked }
        return try ContainerFile.openData(at: thumbDir.appendingPathComponent("\(id).pvlt"), dek: dek)
    }

    func fullImageData(id: String) throws -> Data {
        guard let dek else { throw VaultError.locked }
        return try ContainerFile.openData(at: mediaDir.appendingPathComponent("\(id).pvlt"), dek: dek)
    }

    // MARK: - 删除与回收站

    func softDelete(_ ids: [String]) throws {
        guard var idx = index else { throw VaultError.locked }
        let now = Date()
        for i in idx.photos.indices where ids.contains(idx.photos[i].id) {
            idx.photos[i].deletedAt = now
        }
        idx.updatedAt = now
        try commit(idx)
    }

    func restore(_ ids: [String]) throws {
        guard var idx = index else { throw VaultError.locked }
        for i in idx.photos.indices where ids.contains(idx.photos[i].id) {
            idx.photos[i].deletedAt = nil
        }
        idx.updatedAt = Date()
        try commit(idx)
    }

    func purge(_ ids: [String]) throws {
        guard var idx = index else { throw VaultError.locked }
        for id in ids {
            try? fm.removeItem(at: mediaDir.appendingPathComponent("\(id).pvlt"))
            try? fm.removeItem(at: thumbDir.appendingPathComponent("\(id).pvlt"))
        }
        idx.photos.removeAll { ids.contains($0.id) }
        idx.updatedAt = Date()
        try commit(idx)
    }

    func emptyTrash() throws {
        guard let idx = index else { throw VaultError.locked }
        try purge(idx.trashedPhotos.map(\.id))
    }

    /// 回收站保留 7 天，到期自动清理。App 每次解锁时调用一次。
    @discardableResult
    func autoPurgeTrash(days: Int = 7) throws -> Int {
        guard let idx = index else { return 0 }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        let expired = idx.trashedPhotos.filter { ($0.deletedAt ?? .distantFuture) < cutoff }.map(\.id)
        if expired.isEmpty { return 0 }
        try purge(expired)
        return expired.count
    }

    // MARK: - 清理确认

    func confirmCleanup(batchID: String) throws {
        guard var idx = index else { throw VaultError.locked }
        guard let i = idx.batches.firstIndex(where: { $0.id == batchID }) else { throw VaultError.notFound }
        idx.batches[i].cleanupConfirmed = true
        idx.batches[i].cleanupConfirmedAt = Date()
        idx.updatedAt = Date()
        try commit(idx)
    }

    func confirmAllCleanup() throws {
        guard var idx = index else { throw VaultError.locked }
        for i in idx.batches.indices where !idx.batches[i].cleanupConfirmed {
            idx.batches[i].cleanupConfirmed = true
            idx.batches[i].cleanupConfirmedAt = Date()
        }
        idx.updatedAt = Date()
        try commit(idx)
    }

    // MARK: - 分类

    func createCategory(name: String) throws -> VaultCategory {
        guard var idx = index else { throw VaultError.locked }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw VaultError.notFound }
        let c = VaultCategory(id: UUID().uuidString, name: trimmed, createdAt: Date())
        idx.categories.append(c)
        idx.updatedAt = Date()
        try commit(idx)
        return c
    }

    func deleteCategory(id: String) throws {
        guard var idx = index else { throw VaultError.locked }
        idx.categories.removeAll { $0.id == id }
        for i in idx.photos.indices where idx.photos[i].categoryID == id {
            idx.photos[i].categoryID = nil
        }
        idx.updatedAt = Date()
        try commit(idx)
    }

    func assign(_ photoIDs: [String], to categoryID: String?) throws {
        guard var idx = index else { throw VaultError.locked }
        for i in idx.photos.indices where photoIDs.contains(idx.photos[i].id) {
            idx.photos[i].categoryID = categoryID
        }
        idx.updatedAt = Date()
        try commit(idx)
    }

    // MARK: - 用量

    func storageBreakdown() -> (media: Int64, thumbs: Int64, other: Int64) {
        let m = fm.directorySize(mediaDir)
        let t = fm.directorySize(thumbDir)
        let attrs = try? fm.attributesOfItem(atPath: indexURL.path)
        let indexSize = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let o = fm.directorySize(tempDir) + indexSize
        return (m, t, o)
    }

    // MARK: - 健康检查

    func runHealthCheck() -> [HealthItem] {
        var items: [HealthItem] = []

        // 1. 备份排除
        let rootValues = try? root.resourceValues(forKeys: [.isExcludedFromBackupKey])
        items.append(HealthItem(title: "已排除 iCloud 备份",
                                ok: rootValues?.isExcludedFromBackup == true,
                                detail: rootValues?.isExcludedFromBackup == true ? "保险库目录不会进入 iCloud 备份" : "目录仍可能被备份，请重新解锁一次"))

        // 2. 数据保护等级
        // attributesOfItem 返回的是字符串，不是 FileProtectionType 枚举 —— 转错会永远判为失败
        let attrs = try? fm.attributesOfItem(atPath: root.path)
        let protection = attrs?[.protectionKey] as? String
        let isComplete = (protection == FileProtectionType.complete.rawValue)
        items.append(HealthItem(title: "数据保护：完整保护",
                                ok: isComplete,
                                detail: isComplete ? "锁屏状态下文件由系统加密" : "当前为 \(protection ?? "未知")"))

        // 3. 密钥可用
        items.append(HealthItem(title: "密钥可正常解开",
                                ok: dek != nil,
                                detail: dek != nil ? "数据密钥已在内存中" : "保险库处于锁定状态"))

        // 4. 索引与文件一致
        var missing = 0
        if let idx = index {
            for p in idx.photos where p.isDeleted == false {
                if !fm.fileExists(atPath: mediaDir.appendingPathComponent("\(p.id).pvlt").path) { missing += 1 }
            }
        }
        items.append(HealthItem(title: "索引与文件一致",
                                ok: missing == 0 && index != nil,
                                detail: missing == 0 ? "所有记录都有对应文件" : "有 \(missing) 条记录缺少文件"))

        // 5. 无明文临时文件
        let tempCount = (try? fm.contentsOfDirectory(atPath: tempDir.path).count) ?? 0
        items.append(HealthItem(title: "无明文临时文件残留",
                                ok: tempCount == 0,
                                detail: tempCount == 0 ? "临时目录为空" : "有 \(tempCount) 个临时文件待清理"))

        // 6. 图案锁
        let patternOn = (Self.headerOnDisk()?.slots.pattern != nil)
        let seedOK = KeychainStore.hasDeviceSeed
        items.append(HealthItem(title: "图案锁",
                                ok: !patternOn || seedOK,
                                detail: patternOn ? (seedOK ? "已启用，绑定本机钥匙串" : "图案槽存在但本机密钥丢失，只能用密码") : "未启用"))

        return items
    }

    /// 清理临时目录里的残留（导出/恢复中断会留下）
    func cleanTempFiles() {
        guard let files = try? fm.contentsOfDirectory(atPath: tempDir.path) else { return }
        for f in files { try? fm.removeItem(at: tempDir.appendingPathComponent(f)) }
    }

    // MARK: - 导出

    func exportBackup(password: String, categoryID: String?,
                      progress: @Sendable (Double) -> Void) throws -> URL {
        guard let dek, let idx = index else { throw VaultError.locked }
        if let e = PasswordPolicy.validate(password) { throw e }

        let selected = idx.livePhotos.filter { categoryID == nil || $0.categoryID == categoryID }
        guard !selected.isEmpty else { throw VaultError.notFound }

        let header = BackupFormat.Header(salt: Argon2KDF.randomSalt(),
                                         params: .password,
                                         chunkSize: UInt32(CryptoBox.chunkSize))
        let key = try header.exportKey(password: password)

        let archiveURL = tempDir.appendingPathComponent("export-\(UUID().uuidString).pvar")
        let containerURL = tempDir.appendingPathComponent("export-\(UUID().uuidString).pvlt")
        let writer = try ArchiveWriter(url: archiveURL)

        do {
            for (i, p) in selected.enumerated() {
                let media = try ContainerFile.openData(at: mediaDir.appendingPathComponent("\(p.id).pvlt"), dek: dek)
                let thumb = (try? ContainerFile.openData(at: thumbDir.appendingPathComponent("\(p.id).pvlt"), dek: dek)) ?? Data()
                try writer.append(ArchiveRecord(meta: p, thumb: thumb, media: media))
                progress(Double(i + 1) / Double(selected.count + 1))
            }
            let tail = ArchiveTail(vaultID: doc?.vaultID ?? UUID().uuidString,
                                   createdAt: Date(),
                                   categories: idx.categories,
                                   batches: idx.batches)
            try writer.finish(tail: tail)

            try ContainerFile.seal(fileAt: archiveURL, to: containerURL, dek: key, chunkSize: Int(header.chunkSize))

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmm"
            let name = "PrivateVault_\(formatter.string(from: Date())).vault"
            let outURL = URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Documents", isDirectory: true)
                .appendingPathComponent(name)

            try writeBackup(header: header, container: containerURL, to: outURL)
            progress(1.0)

            try? fm.removeItem(at: archiveURL)
            try? fm.removeItem(at: containerURL)
            return outURL
        } catch {
            writer.abort()
            try? fm.removeItem(at: archiveURL)
            try? fm.removeItem(at: containerURL)
            throw error
        }
    }

    private func writeBackup(header: BackupFormat.Header, container: URL, to out: URL) throws {
        try? fm.removeItem(at: out)
        guard fm.createFile(atPath: out.path, contents: nil,
                            attributes: [.protectionKey: FileProtectionType.complete]),
              let dst = try? FileHandle(forWritingTo: out),
              let src = try? FileHandle(forReadingFrom: container) else {
            throw VaultError.ioFailed("无法写入备份文件")
        }
        defer { try? dst.close(); try? src.close() }

        try dst.write(contentsOf: header.encoded)
        while let chunk = try src.read(upToCount: 4 << 20), !chunk.isEmpty {
            try dst.write(contentsOf: chunk)
        }
        try dst.synchronize()
    }

    // MARK: - 恢复

    func importBackup(at url: URL, password: String,
                      progress: @Sendable (Double) -> Void) throws -> (added: Int, skipped: Int) {
        guard let dek, let idx = index else { throw VaultError.locked }

        guard let fh = try? FileHandle(forReadingFrom: url) else {
            throw VaultError.backupInvalid("文件不可读")
        }
        let headBytes = try fh.read(upToCount: BackupFormat.headerLength) ?? Data()
        try? fh.close()
        guard let header = BackupFormat.Header(bytes: headBytes) else {
            throw VaultError.backupInvalid("不是有效的 .vault 文件")
        }

        let key = try header.exportKey(password: password)

        let archiveURL = tempDir.appendingPathComponent("import-\(UUID().uuidString).pvar")
        do {
            try ContainerFile.open(at: url, to: archiveURL, dek: key, offset: BackupFormat.headerLength)
        } catch {
            try? fm.removeItem(at: archiveURL)
            throw VaultError.backupInvalid("密码不正确，或文件已损坏")
        }
        defer { try? fm.removeItem(at: archiveURL) }

        var added = 0, skipped = 0
        var newIndex = idx
        var restoredIDs: [String] = []
        var filesWritten: [String] = []

        do {
            let reader = try ArchiveReader(url: archiveURL)
            let tail = try reader.readAll { rec in
                if newIndex.photos.contains(where: { $0.id == rec.meta.id }) {
                    skipped += 1
                    return
                }
                let mediaURL = mediaDir.appendingPathComponent("\(rec.meta.id).pvlt")
                let thumbURL = thumbDir.appendingPathComponent("\(rec.meta.id).pvlt")
                try ContainerFile.seal(data: rec.media, to: mediaURL, dek: dek)
                filesWritten.append(mediaURL.path)
                if !rec.thumb.isEmpty {
                    try ContainerFile.seal(data: rec.thumb, to: thumbURL, dek: dek)
                    filesWritten.append(thumbURL.path)
                }
                var meta = rec.meta
                meta.deletedAt = nil
                newIndex.photos.append(meta)
                restoredIDs.append(meta.id)
                added += 1
                progress(Double(added) / Double(max(1, added + skipped)))
            }

            // 恢复分类（同名的不重复建）
            for c in tail.categories where !newIndex.categories.contains(where: { $0.name == c.name }) {
                newIndex.categories.append(VaultCategory(id: UUID().uuidString, name: c.name, createdAt: Date()))
            }

            if !restoredIDs.isEmpty {
                let batch = ImportBatch(id: UUID().uuidString, createdAt: Date(), count: restoredIDs.count,
                                        cleanupConfirmed: true, cleanupConfirmedAt: Date())
                newIndex.batches.append(batch)
                for i in newIndex.photos.indices where restoredIDs.contains(newIndex.photos[i].id) {
                    newIndex.photos[i].batchID = batch.id
                    newIndex.photos[i].categoryID = nil
                }
            }

            newIndex.updatedAt = Date()
            try commit(newIndex)
            progress(1.0)
            return (added, skipped)
        } catch {
            for p in filesWritten { try? fm.removeItem(atPath: p) }
            throw error
        }
    }
}
