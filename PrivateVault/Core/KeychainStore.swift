import Foundation
import Security

/// 只存一样东西：一枚设备本地随机密钥，用于给图案锁"加绑"。
///
/// 为什么图案锁需要它：
/// 3×3 图案的有效组合只有约 1624 种（4 点）。如果只靠 Argon2 派生，
/// 攻击者拿到保险库文件后可以在自己的机器上离线枚举，几小时就能穷尽。
/// 把设备密钥混进 KDF 之后，没有这台手机、没有这个 Keychain 条目，
/// 图案槽在数学上就无法重建 —— 穷举图案这件事失去了意义。
///
/// 代价（必须让用户知道）：换机、刷机、卸载重装后图案锁失效，只能用密码。
/// 密码槽完全不依赖这里，所以永远不会被"锁在门外"。
enum KeychainStore {
    private static let service = "com.privatevault.app"
    private static let seedAccount = "device.seed.v1"
    static let seedLength = 32

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: seedAccount,
        ]
    }

    static func deviceSeed() -> Data? {
        var q = baseQuery()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne

        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess, let data = out as? Data, data.count == seedLength else {
            return nil
        }
        return data
    }

    static var hasDeviceSeed: Bool { deviceSeed() != nil }

    /// 读取，不存在则生成并写入。写入失败会抛错 —— 因为图案锁依赖它，
    /// 静默失败会导致"设置成功但下次解不开"这种最坏情况。
    static func ensureDeviceSeed() throws -> Data {
        if let existing = deviceSeed() { return existing }

        var seed = Data(count: seedLength)
        let rc = seed.withUnsafeMutableBytes { buf -> Int32 in
            SecRandomCopyBytes(kSecRandomDefault, seedLength, buf.baseAddress!)
        }
        guard rc == errSecSuccess else { throw VaultError.cryptoFailed }

        var attrs = baseQuery()
        attrs[kSecValueData as String] = seed
        // ThisDeviceOnly：不进 iCloud 钥匙串、不进加密备份、不随换机迁移
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        attrs[kSecAttrSynchronizable as String] = false

        SecItemDelete(baseQuery() as CFDictionary)
        let status = SecItemAdd(attrs as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw VaultError.ioFailed("无法写入钥匙串（\(status)）")
        }
        return seed
    }

    static func deleteDeviceSeed() {
        SecItemDelete(baseQuery() as CFDictionary)
    }
}
