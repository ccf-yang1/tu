import Foundation

/// 所有磁盘读写都在这个 actor 里串行执行，UI 只 await 结果。
actor Storage {
    static let shared = Storage()

    private let root: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        root = base.appendingPathComponent("Data", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableRoot = root
        try? mutableRoot.setResourceValues(values)
    }

    func url(for name: String) -> URL {
        root.appendingPathComponent(name)
    }

    func write(_ data: Data, to name: String) throws {
        try data.write(to: url(for: name), options: [.atomic, .completeFileProtection])
    }

    func read(_ name: String) throws -> Data {
        try Data(contentsOf: url(for: name))
    }
}
