import Foundation
import CryptoKit

/// 分块认证加密（AES-256-GCM）。
///
/// 关键设计：
/// 1. 每个文件用独立子密钥 `fileKey = HKDF(DEK, salt: fileID)`，
///    这样块序号可以安全地从 0 开始重复，不存在跨文件 nonce 碰撞。
/// 2. 每块的 AAD 绑定「文件头 + 块序号 + 是否末块」，
///    因此重排块、截断文件、把 A 文件的块塞进 B 文件，都会导致校验失败。
/// 3. 只做认证加密，不做"先加密再算哈希"那种可被替换的方案。
enum CryptoBox {
    static let chunkSize = 1 << 20          // 1 MiB
    static let tagLength = 16
    static let nonceLength = 12

    // MARK: 子密钥

    static func fileKey(dek: SymmetricKey, fileID: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: dek,
            salt: fileID,
            info: Data("pvlt-file-v1".utf8),
            outputByteCount: 32
        )
    }

    static func deriveKey(ikm: Data, salt: Data, info: String, length: Int = 32) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: ikm),
            salt: salt,
            info: Data(info.utf8),
            outputByteCount: length
        )
    }

    // MARK: nonce

    /// 12 字节：前 4 字节为 0，后 8 字节为块序号（大端）。
    static func nonce(index: UInt64) -> AES.GCM.Nonce {
        var bytes = [UInt8](repeating: 0, count: nonceLength)
        var v = index
        for i in (4..<12).reversed() {
            bytes[i] = UInt8(v & 0xff)
            v >>= 8
        }
        // 12 字节长度恒定，构造不会失败
        return try! AES.GCM.Nonce(data: Data(bytes))
    }

    // MARK: 单块

    static func sealChunk(_ plain: Data, key: SymmetricKey, index: UInt64, aad: Data) throws -> Data {
        do {
            let box = try AES.GCM.seal(plain, using: key, nonce: nonce(index: index), authenticating: aad)
            return box.ciphertext + box.tag
        } catch {
            throw VaultError.cryptoFailed
        }
    }

    static func openChunk(_ sealed: Data, key: SymmetricKey, index: UInt64, aad: Data) throws -> Data {
        guard sealed.count >= tagLength else { throw VaultError.corrupted }
        let ct = Data(sealed.prefix(sealed.count - tagLength))
        let tag = Data(sealed.suffix(tagLength))
        do {
            let box = try AES.GCM.SealedBox(nonce: nonce(index: index), ciphertext: ct, tag: tag)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            // 密码错和文件损坏在这里不可区分，统一报 corrupted，
            // 但上层在"解锁槽"场景会翻译成 authenticationFailed。
            throw VaultError.corrupted
        }
    }

    /// 把敏感内存擦掉。Swift 的 Data 会被 COW 复制，这做不到绝对可靠，
    /// 但能覆盖常见情形（例如临时明文缓冲）。
    static func wipe(_ data: inout Data) {
        guard !data.isEmpty else { return }
        data.withUnsafeMutableBytes { buf in
            guard let base = buf.baseAddress else { return }
            base.initializeMemory(as: UInt8.self, repeating: 0, count: buf.count)
        }
        data.removeAll(keepingCapacity: false)
    }
}
