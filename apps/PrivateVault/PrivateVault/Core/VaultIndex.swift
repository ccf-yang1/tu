import Foundation

// MARK: - 记录

struct PhotoRecord: Codable, Identifiable, Equatable {
    var id: String                 // UUID 字符串，同时是磁盘文件名
    var byteSize: Int64            // 原图明文字节数
    var pixelWidth: Int
    var pixelHeight: Int
    var importedAt: Date
    var batchID: String
    var categoryID: String?
    var deletedAt: Date?           // 回收站标记，非 nil 表示已在回收站
    var originalName: String?      // 仅存在加密索引里，磁盘上永远看不到

    var isDeleted: Bool { deletedAt != nil }
}

struct ImportBatch: Codable, Identifiable, Equatable {
    var id: String
    var createdAt: Date
    var count: Int
    /// 用户是否已确认把系统相册里的原图删掉了。
    /// 零权限下 App 无法验证，只能记录用户的确认动作。
    var cleanupConfirmed: Bool
    var cleanupConfirmedAt: Date?
}

struct VaultCategory: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var createdAt: Date
}

// MARK: - 索引文档（整体加密后存为 index.pvlt）

struct VaultIndexDoc: Codable {
    static let currentVersion = 1

    var version: Int = VaultIndexDoc.currentVersion
    var photos: [PhotoRecord] = []
    var batches: [ImportBatch] = []
    var categories: [VaultCategory] = []
    var updatedAt: Date = Date()

    // MARK: 查询

    var livePhotos: [PhotoRecord] {
        photos.filter { !$0.isDeleted }.sorted { $0.importedAt > $1.importedAt }
    }

    var trashedPhotos: [PhotoRecord] {
        photos.filter { $0.isDeleted }.sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    var liveBytes: Int64 { livePhotos.reduce(0) { $0 + $1.byteSize } }

    /// 尚未确认清理的批次，最近的在前
    var pendingBatches: [ImportBatch] {
        batches.filter { !$0.cleanupConfirmed }
            .sorted { $0.createdAt > $1.createdAt }
    }

    var pendingCleanupCount: Int {
        let ids = Set(pendingBatches.map(\.id))
        return photos.filter { ids.contains($0.batchID) }.count
    }

    func photos(inBatch batchID: String) -> [PhotoRecord] {
        photos.filter { $0.batchID == batchID }.sorted { $0.importedAt < $1.importedAt }
    }

    func photo(id: String) -> PhotoRecord? {
        photos.first { $0.id == id }
    }

    func category(id: String?) -> VaultCategory? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    mutating func upsert(_ photo: PhotoRecord) {
        if let i = photos.firstIndex(where: { $0.id == photo.id }) {
            photos[i] = photo
        } else {
            photos.append(photo)
        }
        updatedAt = Date()
    }

    mutating func remove(photoID: String) {
        photos.removeAll { $0.id == photoID }
        updatedAt = Date()
    }

    /// 按年月分组，用于时间线
    func groupedByMonth() -> [(key: String, title: String, photos: [PhotoRecord])] {
        let cal = Calendar(identifier: .gregorian)
        var buckets: [String: [PhotoRecord]] = [:]
        for p in livePhotos {
            let c = cal.dateComponents([.year, .month], from: p.importedAt)
            let key = String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
            buckets[key, default: []].append(p)
        }
        return buckets.keys.sorted(by: >).map { key in
            let parts = key.split(separator: "-")
            let title = parts.count == 2 ? "\(parts[0]) 年 \(Int(parts[1]) ?? 0) 月" : key
            return (key, title, buckets[key] ?? [])
        }
    }
}
