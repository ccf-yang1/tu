import Foundation
import CryptoKit

#if canImport(Security)
import Security
#endif

/// 主密钥只存在钥匙串，且是 ThisDeviceOnly：不进 iCloud 钥匙串、不进备份。
enum Keychain {
    private static let service = "com.gitdesk.vault"
    private static let account = "master-key"

    static func loadOrCreateKey() throws -> SymmetricKey {
        if let existing = loadKey() { return existing }
        var bytes = [UInt8](repeating: 0, count: 32)
        #if canImport(Security)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw VaultError.keychain("随机数生成失败 \(status)")
        }
        #else
        var rng = SystemRandomNumberGenerator()
        for i in bytes.indices { bytes[i] = UInt8.random(in: 0...255, using: &rng) }
        #endif
        let key = SymmetricKey(data: Data(bytes))
        try store(key)
        return key
    }

    static func loadKey() -> SymmetricKey? {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, data.count == 32 else {
            return nil
        }
        return SymmetricKey(data: data)
        #else
        // 仅用于 Linux 上的类型检查，真机不会走到这里
        return nil
        #endif
    }

    static func store(_ key: SymmetricKey) throws {
        #if canImport(Security)
        let data = key.withUnsafeBytes { Data($0) }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        var attrs = base
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(attrs as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw VaultError.keychain("写入失败 \(status)")
        }
        #else
        _ = key
        #endif
    }

    /// 清空全部数据时一并删掉密钥，旧密文就彻底读不回来了。
    static func deleteKey() {
        #if canImport(Security)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        #endif
    }
}
