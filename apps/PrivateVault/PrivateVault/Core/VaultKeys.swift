import Foundation
import CryptoKit

// MARK: - 明文头部

/// `header.json` 是唯一以明文存储的结构。
/// 它只包含"要解开需要什么"，不包含"里面有什么"：
/// 无文件名、无数量、无时间线、无尺寸 —— 泄漏它也不会泄漏你的照片信息。
struct VaultSlot: Codable, Equatable {
    var alg: String            // "argon2id"
    var params: Argon2Params
    var salt: Data
    var wrapped: Data          // AES-GCM combined: nonce(12) + ciphertext(32) + tag(16)
    var boundToDevice: Bool
    var updatedAt: Double
}

struct VaultHeaderDoc: Codable {
    struct Slots: Codable {
        var password: VaultSlot
        var pattern: VaultSlot?
    }

    var format: Int
    var vaultID: String
    var createdAt: Double
    var slots: Slots

    static let currentFormat = 1
}

// MARK: - 密钥包装

enum VaultKeys {
    static let dekLength = 32

    static func makeDEK() -> SymmetricKey {
        SymmetricKey(size: .bits256)
    }

    static func dekBytes(_ key: SymmetricKey) -> Data {
        key.withUnsafeBytes { Data($0) }
    }

    // MARK: KEK 派生

    /// 密码 → Argon2id → HKDF(vaultID 作 salt) → KEK
    static func passwordKEK(password: String, slot: VaultSlot, vaultID: String) throws -> SymmetricKey {
        let secret = PasswordPolicy.normalized(password)
        let raw = try Argon2KDF.derive(secret: secret, salt: slot.salt, params: slot.params)
        return CryptoBox.deriveKey(ikm: raw, salt: Data(vaultID.utf8), info: "pvlt-kek-password-v1")
    }

    /// 图案 → Argon2id → 与设备密钥合并 HKDF → KEK
    static func patternKEK(points: [Int], slot: VaultSlot, vaultID: String, deviceSeed: Data) throws -> SymmetricKey {
        let raw = try Argon2KDF.derive(secret: PatternCode.material(points), salt: slot.salt, params: slot.params)
        // 没有 Keychain 里的 deviceSeed，就无法重建这个 KEK
        var material = Data()
        material.append(deviceSeed)
        material.append(raw)
        return CryptoBox.deriveKey(ikm: material, salt: Data(vaultID.utf8), info: "pvlt-kek-pattern-v1")
    }

    // MARK: 包装 / 解包 DEK

    private static func wrapAAD(vaultID: String, slotName: String) -> Data {
        Data("pvlt-wrap-v1|\(vaultID)|\(slotName)".utf8)
    }

    static func wrap(dek: SymmetricKey, kek: SymmetricKey, vaultID: String, slotName: String) throws -> Data {
        do {
            let box = try AES.GCM.seal(dekBytes(dek), using: kek,
                                       authenticating: wrapAAD(vaultID: vaultID, slotName: slotName))
            guard let combined = box.combined else { throw VaultError.cryptoFailed }
            return combined
        } catch let e as VaultError {
            throw e
        } catch {
            throw VaultError.cryptoFailed
        }
    }

    /// 解包失败一律翻译成 authenticationFailed —— 不区分"密码错"和"文件被改"，
    /// 避免给暴力破解者提供任何可用信号。
    static func unwrap(_ blob: Data, kek: SymmetricKey, vaultID: String, slotName: String) throws -> SymmetricKey {
        do {
            let box = try AES.GCM.SealedBox(combined: blob)
            let raw = try AES.GCM.open(box, using: kek,
                                       authenticating: wrapAAD(vaultID: vaultID, slotName: slotName))
            guard raw.count == dekLength else { throw VaultError.authenticationFailed }
            return SymmetricKey(data: raw)
        } catch {
            throw VaultError.authenticationFailed
        }
    }

    // MARK: 构造槽

    static func makePasswordSlot(password: String, dek: SymmetricKey, vaultID: String,
                                 params: Argon2Params = .password) throws -> VaultSlot {
        let salt = Argon2KDF.randomSalt()
        var slot = VaultSlot(alg: "argon2id", params: params, salt: salt, wrapped: Data(),
                             boundToDevice: false, updatedAt: Date().timeIntervalSince1970)
        let kek = try passwordKEK(password: password, slot: slot, vaultID: vaultID)
        slot.wrapped = try wrap(dek: dek, kek: kek, vaultID: vaultID, slotName: "password")
        return slot
    }

    static func makePatternSlot(points: [Int], dek: SymmetricKey, vaultID: String,
                                deviceSeed: Data, params: Argon2Params = .pattern) throws -> VaultSlot {
        let salt = Argon2KDF.randomSalt()
        var slot = VaultSlot(alg: "argon2id", params: params, salt: salt, wrapped: Data(),
                             boundToDevice: true, updatedAt: Date().timeIntervalSince1970)
        let kek = try patternKEK(points: points, slot: slot, vaultID: vaultID, deviceSeed: deviceSeed)
        slot.wrapped = try wrap(dek: dek, kek: kek, vaultID: vaultID, slotName: "pattern")
        return slot
    }
}
