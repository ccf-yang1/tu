import Foundation
import CryptoKit

/// 账号与令牌整体加密成一个文件。密钥在钥匙串，文件本身离开这台设备就是噪声。
actor Vault {
    static let shared = Vault()

    private let folder: URL
    private let fileURL: URL
    private let aad = Data("gitdesk.vault.v1".utf8)
    private var cache: VaultData?

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("GitDesk", isDirectory: true)
        fileURL = folder.appendingPathComponent("vault.bin")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = folder
        try? mutable.setResourceValues(values)
    }

    func load() throws -> VaultData {
        if let cache { return cache }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            let empty = VaultData()
            cache = empty
            return empty
        }
        let blob = try Data(contentsOf: fileURL)
        guard blob.count > 28 else { throw VaultError.corrupted }
        let key = try Keychain.loadOrCreateKey()
        do {
            let box = try AES.GCM.SealedBox(combined: blob)
            let plain = try AES.GCM.open(box, using: key, authenticating: aad)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let data = try decoder.decode(VaultData.self, from: plain)
            cache = data
            return data
        } catch {
            throw VaultError.crypto
        }
    }

    func save(_ data: VaultData) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plain = try encoder.encode(data)
        let key = try Keychain.loadOrCreateKey()
        let sealed = try AES.GCM.seal(plain, using: key, authenticating: aad)
        guard let combined = sealed.combined else { throw VaultError.crypto }
        #if os(iOS)
        try combined.write(to: fileURL, options: [.atomic, .completeFileProtection])
        #else
        try combined.write(to: fileURL, options: [.atomic])
        #endif
        cache = data
    }

    func wipe() throws {
        cache = VaultData()
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
        Keychain.deleteKey()
    }

    func sizeOnDisk() -> Int {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int) ?? 0
    }
}
