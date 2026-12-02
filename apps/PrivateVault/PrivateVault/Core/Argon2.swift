import Foundation

/// Argon2id 参数。两组参数分别对应密码槽与图案槽。
///
/// 参考实测（x86 单核）：64MiB/t=3 约 135ms；iPhone 上约 0.35–0.6s。
/// 图案槽刻意更重：图案本身熵太低，只能靠 KDF 把单次尝试成本抬高。
struct Argon2Params: Codable, Equatable {
    var timeCost: UInt32
    var memoryKiB: UInt32
    var parallelism: UInt32

    static let password = Argon2Params(timeCost: 3, memoryKiB: 65_536, parallelism: 1)
    static let pattern  = Argon2Params(timeCost: 5, memoryKiB: 98_304, parallelism: 1)

    /// 合理性检查，防止读到被改坏的 header 后申请几十 GB 内存。
    var isSane: Bool {
        (1...16).contains(timeCost)
            && (8_192...1_048_576).contains(memoryKiB)
            && (1...8).contains(parallelism)
    }
}

enum Argon2KDF {
    static let saltLength = 16

    static func randomSalt() -> Data {
        var d = Data(count: saltLength)
        _ = d.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, saltLength, $0.baseAddress!) }
        return d
    }

    /// 直接调用官方参考实现，保证与 Python 版 `argon2-cffi` 输出逐字节一致，
    /// 这样桌面端的紧急解密工具才能解开 App 生成的文件。
    static func derive(secret: Data, salt: Data, params: Argon2Params, outLength: Int = 32) throws -> Data {
        guard params.isSane, salt.count >= 8, !secret.isEmpty else { throw VaultError.kdfFailed }

        var out = Data(count: outLength)
        let rc: Int32 = out.withUnsafeMutableBytes { outBuf in
            secret.withUnsafeBytes { pwBuf in
                salt.withUnsafeBytes { saltBuf in
                    argon2id_hash_raw(
                        params.timeCost,
                        params.memoryKiB,
                        params.parallelism,
                        pwBuf.baseAddress, pwBuf.count,
                        saltBuf.baseAddress, saltBuf.count,
                        outBuf.baseAddress, outLength
                    )
                }
            }
        }
        guard rc == ARGON2_OK.rawValue else { throw VaultError.kdfFailed }
        return out
    }
}
