import Foundation
import CryptoKit

/// `.vault` 加密备份格式
///
/// ```
/// 0   4   magic "PVBK"
/// 4   2   version (BE)
/// 6   1   flags
/// 7   1   reserved
/// 8   16  salt（导出密码专用，与库密码无关）
/// 24  4   argon2 timeCost (BE)
/// 28  4   argon2 memoryKiB (BE)
/// 32  4   argon2 parallelism (BE)
/// 36  4   chunkSize (BE)
/// 40  ... 一个标准 PVLT 容器，其明文是下面的归档流
/// ```
///
/// 归档流（仅在内存/受保护的临时文件中短暂存在）：
/// ```
/// "PVAR" | u16 version | u32 recordCount
/// 每条记录： u32 metaLen | metaJSON | u32 thumbLen | thumb | u32 mediaLen | media
/// 尾部：     u32 tailLen | tailJSON
/// ```
enum BackupFormat {
    static let magic: [UInt8] = [0x50, 0x56, 0x42, 0x4B]   // "PVBK"
    static let headerLength = 40
    static let version: UInt16 = 1
    static let fileExtension = "vault"

    struct Header {
        var salt: Data
        var params: Argon2Params
        var chunkSize: UInt32

        var encoded: Data {
            var d = Data(capacity: BackupFormat.headerLength)
            d.append(contentsOf: BackupFormat.magic)
            d.appendBE(BackupFormat.version)
            d.append(0)                                   // flags
            d.append(0)                                   // reserved
            d.append(salt)
            d.appendBE(params.timeCost)
            d.appendBE(params.memoryKiB)
            d.appendBE(params.parallelism)
            d.appendBE(chunkSize)
            return d
        }

        init(salt: Data, params: Argon2Params, chunkSize: UInt32) {
            self.salt = salt
            self.params = params
            self.chunkSize = chunkSize
        }

        init?(bytes: Data) {
            guard bytes.count >= BackupFormat.headerLength else { return nil }
            let b = [UInt8](bytes.prefix(BackupFormat.headerLength))
            guard Array(b[0..<4]) == BackupFormat.magic,
                  UInt16(b[4]) << 8 | UInt16(b[5]) == BackupFormat.version else { return nil }
            salt = Data(b[8..<24])
            func u32(_ o: Int) -> UInt32 {
                UInt32(b[o]) << 24 | UInt32(b[o + 1]) << 16 | UInt32(b[o + 2]) << 8 | UInt32(b[o + 3])
            }
            params = Argon2Params(timeCost: u32(24), memoryKiB: u32(28), parallelism: u32(32))
            chunkSize = u32(36)
            guard params.isSane, (4096...(64 << 20)).contains(chunkSize) else { return nil }
        }

        /// 导出密码与库密码完全分离：这个 KEK 只用于这一个备份文件。
        func exportKey(password: String) throws -> SymmetricKey {
            let raw = try Argon2KDF.derive(secret: PasswordPolicy.normalized(password),
                                           salt: salt, params: params)
            return CryptoBox.deriveKey(ikm: raw, salt: salt, info: "pvlt-backup-key-v1")
        }
    }
}

// MARK: - 归档记录

struct ArchiveRecord {
    var meta: PhotoRecord
    var thumb: Data
    var media: Data
}

struct ArchiveTail: Codable {
    var vaultID: String
    var createdAt: Date
    var categories: [VaultCategory]
    var batches: [ImportBatch]
}

// MARK: - 写

final class ArchiveWriter {
    private let handle: FileHandle
    private let url: URL
    private var count: UInt32 = 0

    init(url: URL) throws {
        self.url = url
        let fm = FileManager.default
        try? fm.removeItem(at: url)
        guard fm.createFile(atPath: url.path, contents: nil,
                            attributes: [.protectionKey: FileProtectionType.complete]) else {
            throw VaultError.ioFailed("无法创建归档临时文件")
        }
        guard let h = try? FileHandle(forWritingTo: url) else {
            throw VaultError.ioFailed("无法写入归档临时文件")
        }
        handle = h
        var head = Data("PVAR".utf8)
        head.appendBE(UInt16(1))
        head.appendBE(UInt32(0))     // count 占位，finish 时回填
        try handle.write(contentsOf: head)
    }

    func append(_ record: ArchiveRecord) throws {
        let metaData = try JSONEncoder().encode(record.meta)
        var buf = Data()
        buf.appendBE(UInt32(metaData.count))
        buf.append(metaData)
        buf.appendBE(UInt32(record.thumb.count))
        buf.append(record.thumb)
        buf.appendBE(UInt32(record.media.count))
        buf.append(record.media)
        try handle.write(contentsOf: buf)
        count += 1
    }

    func finish(tail: ArchiveTail) throws {
        let tailData = try JSONEncoder().encode(tail)
        var buf = Data()
        buf.appendBE(UInt32(tailData.count))
        buf.append(tailData)
        try handle.write(contentsOf: buf)

        // 回填记录数
        try handle.seek(toOffset: 6)
        var c = Data()
        c.appendBE(count)
        try handle.write(contentsOf: c)

        try handle.synchronize()
        try handle.close()
    }

    func abort() {
        try? handle.close()
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - 读

final class ArchiveReader {
    private let handle: FileHandle

    init(url: URL) throws {
        guard let h = try? FileHandle(forReadingFrom: url) else {
            throw VaultError.backupInvalid("归档不可读")
        }
        handle = h
        guard let head = try h.read(upToCount: 10), head.count == 10 else {
            throw VaultError.backupInvalid("归档头不完整")
        }
        let b = [UInt8](head)
        guard Array(b[0..<4]) == Array("PVAR".utf8) else {
            throw VaultError.backupInvalid("归档标识不正确")
        }
        let ver = UInt16(b[4]) << 8 | UInt16(b[5])
        guard ver == 1 else { throw VaultError.backupInvalid("不支持的归档版本 \(ver)") }
    }

    deinit { try? handle.close() }

    private func readU32() throws -> UInt32 {
        guard let d = try handle.read(upToCount: 4), d.count == 4 else {
            throw VaultError.backupInvalid("归档被截断")
        }
        let b = [UInt8](d)
        return UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3])
    }

    private func readBlock(_ n: Int) throws -> Data {
        guard n >= 0, n <= 1 << 30 else { throw VaultError.backupInvalid("归档字段长度异常") }
        guard let d = try handle.read(upToCount: n), d.count == n else {
            throw VaultError.backupInvalid("归档被截断")
        }
        return d
    }

    /// 顺序消费所有记录，最后返回尾部信息。
    @discardableResult
    func readAll(onRecord: (ArchiveRecord) throws -> Void) throws -> ArchiveTail {
        let count = try readU32()
        guard count <= 2_000_000 else { throw VaultError.backupInvalid("记录数异常") }

        for _ in 0..<count {
            let metaLen = Int(try readU32())
            let metaData = try readBlock(metaLen)
            let meta = try JSONDecoder().decode(PhotoRecord.self, from: metaData)

            let thumbLen = Int(try readU32())
            let thumb = try readBlock(thumbLen)

            let mediaLen = Int(try readU32())
            let media = try readBlock(mediaLen)

            try onRecord(ArchiveRecord(meta: meta, thumb: thumb, media: media))
        }

        let tailLen = Int(try readU32())
        let tailData = try readBlock(tailLen)
        return try JSONDecoder().decode(ArchiveTail.self, from: tailData)
    }
}
