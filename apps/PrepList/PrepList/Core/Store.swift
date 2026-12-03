import Foundation

struct BackupInfo: Identifiable, Hashable {
    let name: String
    let date: Date
    let itemCount: Int
    let bytes: Int

    var id: String { name }

    var sizeText: String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.0f KB", Double(bytes) / 1024) }
        return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
    }
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case json
    case csv

    var id: String { rawValue }
    var title: String { self == .json ? "JSON 完整备份" : "CSV 表格" }
    var detail: String {
        self == .json ? "保留全部字段，可原样导回" : "可用 Excel / 数字表格打开，只读"
    }
    var ext: String { rawValue }
}

enum StoreError: LocalizedError {
    case corrupted
    case badFile

    var errorDescription: String? {
        switch self {
        case .corrupted: return "数据文件损坏，已保留原文件"
        case .badFile: return "这个文件不是孕育清单的备份"
        }
    }
}

/// 所有磁盘读写串行化。UI 只拿不可变的值。
actor Store {
    static let shared = Store()

    private let fm = FileManager.default
    private let root: URL
    private let dataURL: URL
    private let backupDir: URL
    private let exportDir: URL

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("PrepList", isDirectory: true)
        dataURL = root.appendingPathComponent("data.json")
        backupDir = root.appendingPathComponent("Backups", isDirectory: true)
        exportDir = FileManager.default.temporaryDirectory.appendingPathComponent("PrepListExport", isDirectory: true)

        for dir in [root, backupDir, exportDir] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableRoot = root
        try? mutableRoot.setResourceValues(values)
    }

    // MARK: 读取 / 写入

    func load() -> Doc? {
        guard fm.fileExists(atPath: dataURL.path) else { return nil }
        do {
            let data = try Data(contentsOf: dataURL)
            return try Store.decoder.decode(Doc.self, from: data)
        } catch {
            // 坏文件留档，避免被下一次保存直接覆盖
            let stamp = Int(Date().timeIntervalSince1970)
            let broken = root.appendingPathComponent("data-broken-\(stamp).json")
            try? fm.moveItem(at: dataURL, to: broken)
            return nil
        }
    }

    func save(_ doc: Doc) throws {
        let data = try Store.encoder.encode(doc)
        try data.write(to: dataURL, options: [.atomic, .completeFileProtection])
    }

    func dataFileSize() -> Int {
        let attrs = try? fm.attributesOfItem(atPath: dataURL.path)
        return (attrs?[.size] as? NSNumber)?.intValue ?? 0
    }

    // MARK: 备份

    @discardableResult
    func backup(_ doc: Doc, force: Bool = false) -> URL? {
        let now = Date()
        if !force, let last = doc.lastBackupAt, now.timeIntervalSince(last) < 12 * 3600 {
            return nil
        }
        let name = "backup-\(Self.fileStamp.string(from: now)).json"
        do {
            let data = try Store.encoder.encode(doc)
            try data.write(to: backupDir.appendingPathComponent(name), options: [.atomic, .completeFileProtection])
            prune()
            return backupDir.appendingPathComponent(name)
        } catch {
            return nil
        }
    }

    func listBackups() -> [BackupInfo] {
        let names = (try? fm.contentsOfDirectory(atPath: backupDir.path)) ?? []
        var result: [BackupInfo] = []
        for name in names where name.hasSuffix(".json") {
            let url = backupDir.appendingPathComponent(name)
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let date = (attrs?[.modificationDate] as? Date) ?? Date.distantPast
            let bytes = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            var count = 0
            if let data = try? Data(contentsOf: url),
               let doc = try? Store.decoder.decode(Doc.self, from: data) {
                count = doc.items.filter { $0.kind == .supply }.count
            }
            result.append(BackupInfo(name: name, date: date, itemCount: count, bytes: bytes))
        }
        return result.sorted { $0.date > $1.date }
    }

    func loadBackup(name: String) throws -> Doc {
        let url = backupDir.appendingPathComponent(name)
        let data = try Data(contentsOf: url)
        return try Store.decoder.decode(Doc.self, from: data)
    }

    func deleteBackup(name: String) {
        try? fm.removeItem(at: backupDir.appendingPathComponent(name))
    }

    private func prune(limit: Int = 7) {
        let all = listBackups()
        guard all.count > limit else { return }
        for info in all.dropFirst(limit) {
            try? fm.removeItem(at: backupDir.appendingPathComponent(info.name))
        }
    }

    // MARK: 导出 / 导入

    func export(_ doc: Doc, format: ExportFormat) throws -> URL {
        try? fm.createDirectory(at: exportDir, withIntermediateDirectories: true)
        let name = "孕育清单-\(Self.dayStamp.string(from: Date())).\(format.ext)"
        let url = exportDir.appendingPathComponent(name)
        try? fm.removeItem(at: url)

        switch format {
        case .json:
            try Store.encoder.encode(doc).write(to: url, options: .atomic)
        case .csv:
            let csv = Self.csv(from: doc)
            // 带 BOM，Excel 打开不乱码
            var data = Data([0xEF, 0xBB, 0xBF])
            data.append(csv.data(using: .utf8) ?? Data())
            try data.write(to: url, options: .atomic)
        }
        return url
    }

    /// 只负责解码，文件读取和沙盒权限留给 UI 层（Core 保持平台无关）
    func decodeDoc(from data: Data) throws -> Doc {
        guard let doc = try? Store.decoder.decode(Doc.self, from: data),
              !doc.categories.isEmpty || !doc.items.isEmpty else {
            throw StoreError.badFile
        }
        return doc
    }

    /// 清空：只删数据文件，保留备份目录（万一后悔还能找回）
    func wipeData() {
        try? fm.removeItem(at: dataURL)
    }

    func wipeAll() {
        try? fm.removeItem(at: dataURL)
        try? fm.removeItem(at: backupDir)
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
    }

    // MARK: 格式化

    private static let fileStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    private static let dayStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private static func csv(from doc: Doc) -> String {
        let cats = Dictionary(uniqueKeysWithValues: doc.categories.map { ($0.id, $0.name) })
        var lines = ["归属,类型,名称,分类,时间,数量,单位,已买,备注"]
        for item in doc.items.sorted(by: { $0.offsetDays < $1.offsetDays }) {
            let side = item.side == .mom ? "妈妈" : "宝宝"
            let kind = item.kind == .supply ? "物资" : "注意事项"
            let cat = cats[item.categoryID] ?? "未分类"
            let time = Fmt.offsetLabel(side: item.side, offset: item.offsetDays)
            let qty = item.kind == .supply ? item.quantityText : ""
            let bought = item.kind == .supply ? (item.isBought ? "是" : "否") : ""
            let row = [side, kind, item.title, cat, time, qty.components(separatedBy: " ").first ?? "", item.unit, bought, item.note]
                .map(Self.escape)
                .joined(separator: ",")
            lines.append(row)
        }
        return lines.joined(separator: "\r\n")
    }

    private static func escape(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}
