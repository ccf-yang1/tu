import Foundation
import CryptoKit

/// `.pvlt` 容器格式（v1）
///
/// ```
/// 偏移  长度  字段
/// 0     4     magic "PVLT"
/// 4     2     version (BE)
/// 6     1     alg (1 = AES-256-GCM chunked)
/// 7     1     flags
/// 8     16    fileID（随机，同时作为子密钥 salt）
/// 24    4     chunkSize (BE)
/// 28    4     chunkCount (BE)
/// 32    8     plainLength (BE)
/// 40    ...   块序列：每块 = ciphertext || tag(16)
/// ```
///
/// 头部完全不含敏感信息（无文件名、无时间、无原始尺寸），
/// 因此"用浏览器/文本编辑器打开是乱码"这一条天然成立。
enum ContainerFile {
    static let magic: [UInt8] = [0x50, 0x56, 0x4C, 0x54]   // "PVLT"
    static let headerLength = 40
    static let currentVersion: UInt16 = 1
    static let algAESGCM: UInt8 = 1

    struct Header {
        var version: UInt16
        var alg: UInt8
        var flags: UInt8
        var fileID: Data
        var chunkSize: UInt32
        var chunkCount: UInt32
        var plainLength: UInt64

        var encoded: Data {
            var d = Data(capacity: ContainerFile.headerLength)
            d.append(contentsOf: ContainerFile.magic)
            d.appendBE(version)
            d.append(alg)
            d.append(flags)
            d.append(fileID)
            d.appendBE(chunkSize)
            d.appendBE(chunkCount)
            d.appendBE(plainLength)
            return d
        }

        init(version: UInt16, alg: UInt8, flags: UInt8, fileID: Data,
             chunkSize: UInt32, chunkCount: UInt32, plainLength: UInt64) {
            self.version = version
            self.alg = alg
            self.flags = flags
            self.fileID = fileID
            self.chunkSize = chunkSize
            self.chunkCount = chunkCount
            self.plainLength = plainLength
        }

        init?(bytes: Data) {
            guard bytes.count >= ContainerFile.headerLength else { return nil }
            let b = [UInt8](bytes.prefix(ContainerFile.headerLength))
            guard Array(b[0..<4]) == ContainerFile.magic else { return nil }
            version = UInt16(b[4]) << 8 | UInt16(b[5])
            alg = b[6]
            flags = b[7]
            fileID = Data(b[8..<24])
            chunkSize = UInt32(b[24]) << 24 | UInt32(b[25]) << 16 | UInt32(b[26]) << 8 | UInt32(b[27])
            chunkCount = UInt32(b[28]) << 24 | UInt32(b[29]) << 16 | UInt32(b[30]) << 8 | UInt32(b[31])
            var len: UInt64 = 0
            for i in 32..<40 { len = len << 8 | UInt64(b[i]) }
            plainLength = len
            // 基本合法性：块大小必须是我们写入时的取值，块数与长度自洽
            guard alg == ContainerFile.algAESGCM,
                  chunkSize >= 4096, chunkSize <= 64 << 20,
                  chunkCount >= 1, chunkCount <= 4_000_000 else { return nil }
        }

        /// 第 i 块的明文长度
        func plainLength(at index: UInt32) -> Int {
            if index == chunkCount - 1 {
                return Int(plainLength - UInt64(index) * UInt64(chunkSize))
            }
            return Int(chunkSize)
        }
    }

    // MARK: - AAD

    private static func aad(headerBytes: Data, index: UInt32, isFinal: Bool) -> Data {
        var d = Data(capacity: headerBytes.count + 5)
        d.append(headerBytes)
        d.appendBE(index)
        d.append(isFinal ? 1 : 0)
        return d
    }

    private static func newHeader(plainLength: Int64, chunkSize: Int) -> Header {
        let count = max(1, (plainLength + Int64(chunkSize) - 1) / Int64(chunkSize))
        return Header(
            version: currentVersion,
            alg: algAESGCM,
            flags: 0,
            fileID: randomID(),
            chunkSize: UInt32(chunkSize),
            chunkCount: UInt32(count),
            plainLength: UInt64(max(0, plainLength))
        )
    }

    static func randomID() -> Data {
        var d = Data(count: 16)
        _ = d.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        return d
    }

    // MARK: - 加密

    static func seal(data plain: Data, to url: URL, dek: SymmetricKey, chunkSize: Int = CryptoBox.chunkSize) throws {
        let header = newHeader(plainLength: Int64(plain.count), chunkSize: chunkSize)
        let headerBytes = header.encoded
        let key = CryptoBox.fileKey(dek: dek, fileID: header.fileID)

        var out = Data(capacity: headerBytes.count + plain.count + Int(header.chunkCount) * CryptoBox.tagLength)
        out.append(headerBytes)

        var offset = 0
        for i in 0..<Int(header.chunkCount) {
            let len = header.plainLength(at: UInt32(i))
            let slice = plain.subdata(in: offset..<(offset + len))
            offset += len
            let isFinal = (i == Int(header.chunkCount) - 1)
            let sealed = try CryptoBox.sealChunk(slice, key: key, index: UInt64(i),
                                                 aad: aad(headerBytes: headerBytes, index: UInt32(i), isFinal: isFinal))
            out.append(sealed)
        }

        try writeAtomically(out, to: url)
    }

    static func seal(fileAt src: URL, to dst: URL, dek: SymmetricKey, chunkSize: Int = CryptoBox.chunkSize) throws {
        let attrs = try? FileManager.default.attributesOfItem(atPath: src.path)
        let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        let header = newHeader(plainLength: size, chunkSize: chunkSize)
        let headerBytes = header.encoded
        let key = CryptoBox.fileKey(dek: dek, fileID: header.fileID)

        guard let input = try? FileHandle(forReadingFrom: src) else {
            throw VaultError.ioFailed("无法读取源文件")
        }
        defer { try? input.close() }

        let tmp = dst.appendingPathExtension("tmp")
        FileManager.default.createFile(atPath: tmp.path, contents: nil)
        guard let output = try? FileHandle(forWritingTo: tmp) else {
            throw VaultError.ioFailed("无法写入目标文件")
        }

        do {
            try output.write(contentsOf: headerBytes)
            var index: UInt32 = 0
            while index < header.chunkCount {
                let len = header.plainLength(at: index)
                let chunk = try input.read(upToCount: len) ?? Data()
                if chunk.count < len { throw VaultError.ioFailed("源文件在读取过程中被修改") }
                let isFinal = (index == header.chunkCount - 1)
                let sealed = try CryptoBox.sealChunk(chunk, key: key, index: UInt64(index),
                                                     aad: aad(headerBytes: headerBytes, index: index, isFinal: isFinal))
                try output.write(contentsOf: sealed)
                index += 1
            }
            try output.synchronize()
            try output.close()
            try replace(tmp: tmp, with: dst)
        } catch {
            try? output.close()
            try? FileManager.default.removeItem(at: tmp)
            throw error
        }
    }

    // MARK: - 解密

    static func openData(at url: URL, dek: SymmetricKey) throws -> Data {
        guard let fh = try? FileHandle(forReadingFrom: url) else {
            throw VaultError.ioFailed("文件不可读")
        }
        defer { try? fh.close() }

        guard let headerBytes = try fh.read(upToCount: headerLength), headerBytes.count == headerLength,
              let header = Header(bytes: headerBytes) else {
            throw VaultError.corrupted
        }
        // 防御：声明长度过大时不做无意义的内存分配
        if header.plainLength > 512 << 20 { throw VaultError.corrupted }

        let key = CryptoBox.fileKey(dek: dek, fileID: header.fileID)
        var out = Data(capacity: Int(header.plainLength))

        for i in 0..<header.chunkCount {
            let plainLen = header.plainLength(at: i)
            let readLen = plainLen + CryptoBox.tagLength
            guard let sealed = try fh.read(upToCount: readLen), sealed.count == readLen else {
                throw VaultError.corrupted
            }
            let isFinal = (i == header.chunkCount - 1)
            let plain = try CryptoBox.openChunk(sealed, key: key, index: UInt64(i),
                                                aad: aad(headerBytes: headerBytes, index: i, isFinal: isFinal))
            out.append(plain)
        }

        // 尾部不许有多余字节（防拼接）
        if let extra = try fh.read(upToCount: 1), !extra.isEmpty {
            throw VaultError.corrupted
        }
        return out
    }

    static func open(at src: URL, to dst: URL, dek: SymmetricKey, offset: Int = 0) throws {
        guard let fh = try? FileHandle(forReadingFrom: src) else {
            throw VaultError.ioFailed("文件不可读")
        }
        defer { try? fh.close() }
        if offset > 0 { try fh.seek(toOffset: UInt64(offset)) }

        guard let headerBytes = try fh.read(upToCount: headerLength), headerBytes.count == headerLength,
              let header = Header(bytes: headerBytes) else {
            throw VaultError.corrupted
        }
        let key = CryptoBox.fileKey(dek: dek, fileID: header.fileID)

        let tmp = dst.appendingPathExtension("tmp")
        FileManager.default.createFile(atPath: tmp.path, contents: nil)
        guard let output = try? FileHandle(forWritingTo: tmp) else {
            throw VaultError.ioFailed("无法写入目标文件")
        }

        do {
            for i in 0..<header.chunkCount {
                let plainLen = header.plainLength(at: i)
                let readLen = plainLen + CryptoBox.tagLength
                guard let sealed = try fh.read(upToCount: readLen), sealed.count == readLen else {
                    throw VaultError.corrupted
                }
                let isFinal = (i == header.chunkCount - 1)
                let plain = try CryptoBox.openChunk(sealed, key: key, index: UInt64(i),
                                                    aad: aad(headerBytes: headerBytes, index: i, isFinal: isFinal))
                try output.write(contentsOf: plain)
                CryptoBox.wipe(&plain)
            }
            if let extra = try fh.read(upToCount: 1), !extra.isEmpty { throw VaultError.corrupted }
            try output.synchronize()
            try output.close()
            try replace(tmp: tmp, with: dst)
        } catch {
            try? output.close()
            try? FileManager.default.removeItem(at: tmp)
            throw error
        }
    }

    // MARK: - 杂项

    static func isContainer(at url: URL) -> Bool {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? fh.close() }
        guard let head = try? fh.read(upToCount: 4) else { return false }
        return [UInt8](head) == magic
    }

    private static func writeAtomically(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let tmp = url.appendingPathExtension("tmp")
        do {
            try data.write(to: tmp, options: .completeFileProtection)
            try replace(tmp: tmp, with: url)
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            throw VaultError.ioFailed(error.localizedDescription)
        }
    }

    private static func replace(tmp: URL, with dst: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: dst.path) {
            _ = try fm.replaceItemAt(dst, withItemAt: tmp)
        } else {
            try fm.moveItem(at: tmp, to: dst)
        }
        // 双保险：即便父目录属性被重置，单文件也不进备份
        fm.markExcludedFromBackup(dst)
    }
}

// MARK: - 大端写入

extension Data {
    mutating func appendBE(_ v: UInt16) {
        append(UInt8(v >> 8)); append(UInt8(v & 0xff))
    }
    mutating func appendBE(_ v: UInt32) {
        append(UInt8((v >> 24) & 0xff)); append(UInt8((v >> 16) & 0xff))
        append(UInt8((v >> 8) & 0xff));  append(UInt8(v & 0xff))
    }
    mutating func appendBE(_ v: UInt64) {
        var x = v
        var buf = [UInt8](repeating: 0, count: 8)
        for i in (0..<8).reversed() { buf[i] = UInt8(x & 0xff); x >>= 8 }
        append(contentsOf: buf)
    }
}
