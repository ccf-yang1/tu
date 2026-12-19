import Foundation

/// 词库词条（pinyin 为带 ' 的音节串，例如 ni'hao）
struct DictWord: Equatable {
    let word: String
    let pinyin: String
    let freq: UInt32
}

/// 只读词库：mmap 加载 ime_words.bin + open-addressing hash 索引 ime_words.idx；
/// 单字表 ime_single.bin；短前缀 Top 表 ime_prefix.bin（构建期由 tools/build_ime_dict.py 生成）。
/// 不整表读入内存：每次查表按偏移读少量字节，进程 RSS 增量约为实际命中页。
final class DictStore {
    static let shared = DictStore()

    // 二进制布局常量
    private let wordHeaderSize = 8          // magic(4) + count(4)
    private let wordOffsetSize = 4          // u32
    private let idxHeaderSize = 8           // magic(4) + mask(4)
    private let idxSlotSize = 12            // hash u32 + entry u32 + count u16
    private let singleHeaderSize = 8        // magic(4) + count(4)

    private var wordData: Data?
    private var idxData: Data?
    private var singleData: Data?
    private var wordCount = 0
    private var wordDataStart = 0
    private var singleCount = 0
    private var singleDataStart = 0

    private var prefixTable: [String: [Int]]?
    private var prefixResultCache: [String: [DictWord]] = [:]
    private var syllableWeights: [(syllable: String, weight: Double)]?
    private var syllableSetCache: Set<String>?

    private init() {}

    // MARK: - 资源定位

    private func resourceURL(_ name: String, _ ext: String) -> URL? {
        if let dir = ProcessInfo.processInfo.environment["IME_DICT_DIR"], !dir.isEmpty {
            let candidate = URL(fileURLWithPath: dir).appendingPathComponent("\(name).\(ext)")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return Bundle.main.url(forResource: name, withExtension: ext)
    }

    private func loadMapped(_ name: String, _ ext: String) -> Data? {
        guard let url = resourceURL(name, ext) else { return nil }
        return try? Data(contentsOf: url, options: .mappedIfSafe)
    }

    // MARK: - 字节读取

    @inline(__always) private func byte(_ d: Data, _ offset: Int) -> UInt8 {
        d[d.startIndex + offset]
    }

    @inline(__always) private func u16(_ d: Data, _ offset: Int) -> UInt16 {
        let base = d.startIndex + offset
        return UInt16(d[base]) | (UInt16(d[base + 1]) << 8)
    }

    @inline(__always) private func u32(_ d: Data, _ offset: Int) -> UInt32 {
        let base = d.startIndex + offset
        return UInt32(d[base])
            | (UInt32(d[base + 1]) << 8)
            | (UInt32(d[base + 2]) << 16)
            | (UInt32(d[base + 3]) << 24)
    }

    private func str(_ d: Data, _ offset: Int, _ length: Int) -> String {
        let base = d.startIndex + offset
        guard length > 0, base >= d.startIndex, base + length <= d.endIndex else { return "" }
        return String(decoding: d[base..<(base + length)], as: UTF8.self)
    }

    private static func fnv1a(_ text: String) -> UInt32 {
        var h: UInt32 = 0x811C_9DC5
        for b in text.utf8 {
            h ^= UInt32(b)
            h = h &* 0x0100_0193
        }
        return h == 0 ? 1 : h
    }

    // MARK: - 惰性加载

    private func ensureWords() {
        guard wordData == nil else { return }
        guard let d = loadMapped("ime_words", "bin"), d.count >= wordHeaderSize, d.count >= 4,
              str(d, 0, 4) == "JPW2" else { return }
        let count = Int(u32(d, 4))
        let start = wordHeaderSize + wordOffsetSize * (count + 1)
        guard start <= d.count else { return }
        wordCount = count
        wordDataStart = start
        wordData = d
        idxData = loadMapped("ime_words", "idx")
    }

    private func ensureSingle() {
        guard singleData == nil else { return }
        guard let d = loadMapped("ime_single", "bin"), d.count >= singleHeaderSize,
              str(d, 0, 4) == "JPS2" else { return }
        let count = Int(u32(d, 4))
        let start = singleHeaderSize + wordOffsetSize * (count + 1)
        guard start <= d.count else { return }
        singleCount = count
        singleDataStart = start
        singleData = d
    }

    private func ensurePrefix() {
        guard prefixTable == nil else { return }
        prefixTable = [:]
        guard let d = loadMapped("ime_prefix", "bin"), d.count >= 8, str(d, 0, 4) == "JPP1" else { return }
        let count = Int(u32(d, 4))
        var p = 8
        var table: [String: [Int]] = [:]
        table.reserveCapacity(count)
        for _ in 0..<count {
            guard p < d.count else { break }
            let prefixLen = Int(byte(d, p)); p += 1
            let prefix = str(d, p, prefixLen); p += prefixLen
            guard p < d.count else { break }
            let n = Int(byte(d, p)); p += 1
            var list: [Int] = []
            list.reserveCapacity(n)
            for _ in 0..<n {
                guard p + 4 <= d.count else { break }
                list.append(Int(u32(d, p)))
                p += 4
            }
            table[prefix] = list
        }
        prefixTable = table
    }

    // MARK: - 词组读取

    private func wordEntry(at index: Int) -> DictWord? {
        guard let d = wordData, index >= 0, index < wordCount else { return nil }
        let offsetsStart = wordHeaderSize
        let beginOff = wordDataStart + Int(u32(d, offsetsStart + index * wordOffsetSize))
        let endOff = wordDataStart + Int(u32(d, offsetsStart + (index + 1) * wordOffsetSize))
        guard beginOff >= wordDataStart, endOff <= d.count, beginOff < endOff else { return nil }
        var p = beginOff
        let pyLen = Int(byte(d, p)); p += 1
        let py = str(d, p, pyLen); p += pyLen
        guard p < endOff else { return nil }
        let wLen = Int(byte(d, p)); p += 1
        let word = str(d, p, wLen); p += wLen
        guard p + 4 <= endOff else { return nil }
        let freq = u32(d, p)
        return DictWord(word: word, pinyin: py, freq: freq)
    }

    /// 精确查词：key 为带 ' 的拼音串（ni'hao）；同 key 词条按词频降序连续存放
    func lookup(key: String, limit: Int = 30) -> [DictWord] {
        ensureWords()
        guard let idx = idxData, wordData != nil, !key.isEmpty,
              idx.count >= idxHeaderSize, str(idx, 0, 4) == "JPI1" else { return [] }
        let mask = Int(u32(idx, 4))
        guard mask >= 0 else { return [] }
        let hash = Self.fnv1a(key)
        var slot = Int(hash) & mask
        var probes = 0
        while probes <= mask {
            let base = idxHeaderSize + slot * idxSlotSize
            guard base + idxSlotSize <= idx.count else { return [] }
            let storedHash = u32(idx, base)
            if storedHash == 0 { return [] }
            if storedHash == hash {
                let entryIndex = Int(u32(idx, base + 4))
                let count = Int(u16(idx, base + 8))
                if let first = wordEntry(at: entryIndex), first.pinyin == key {
                    var out: [DictWord] = []
                    out.reserveCapacity(min(count, limit))
                    for i in 0..<min(count, limit) {
                        if let w = wordEntry(at: entryIndex + i) { out.append(w) }
                    }
                    return out
                }
            }
            slot = (slot + 1) & mask
            probes += 1
        }
        return []
    }

    /// 前缀补全：flat 为纯字母拼音（nih）；短前缀走 Top 表，其余按 flat 排序二分扫描
    func prefixTop(flat: String, limit: Int = 12) -> [DictWord] {
        guard !flat.isEmpty else { return [] }
        ensureWords()
        guard wordData != nil else { return [] }
        let cacheKey = "\(flat)|\(limit)"
        if let cached = prefixResultCache[cacheKey] { return cached }
        var result: [DictWord]
        if flat.count <= 3 {
            ensurePrefix()
            if let list = prefixTable?[flat], !list.isEmpty {
                var out: [DictWord] = []
                for index in list {
                    guard out.count < limit else { break }
                    if let w = wordEntry(at: index) { out.append(w) }
                }
                result = out
            } else {
                result = scanPrefix(flat: flat, limit: limit)
            }
        } else {
            result = scanPrefix(flat: flat, limit: limit)
        }
        if prefixResultCache.count >= 256 { prefixResultCache.removeAll(keepingCapacity: true) }
        prefixResultCache[cacheKey] = result
        return result
    }

    private func flatPinyin(of entry: DictWord) -> String {
        entry.pinyin.replacingOccurrences(of: "'", with: "")
    }

    private func scanPrefix(flat: String, limit: Int) -> [DictWord] {
        guard wordCount > 0 else { return [] }
        var lo = 0
        var hi = wordCount
        while lo < hi {
            let mid = (lo + hi) / 2
            guard let e = wordEntry(at: mid) else { break }
            if flatPinyin(of: e) < flat {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        var found: [DictWord] = []
        let scanCap = 500
        var index = lo
        while index < wordCount && found.count < scanCap {
            guard let e = wordEntry(at: index) else { break }
            if !flatPinyin(of: e).hasPrefix(flat) { break }
            found.append(e)
            index += 1
        }
        found.sort { $0.freq > $1.freq }
        return Array(found.prefix(limit))
    }

    // MARK: - 单字表

    private func singleEntryLayout(at index: Int) -> (syllable: String, bodyStart: Int, end: Int, charCount: Int)? {
        guard let d = singleData, index >= 0, index < singleCount else { return nil }
        let beginOff = singleDataStart + Int(u32(d, wordHeaderSize + index * wordOffsetSize))
        let endOff = singleDataStart + Int(u32(d, wordHeaderSize + (index + 1) * wordOffsetSize))
        guard beginOff >= singleDataStart, endOff <= d.count, beginOff < endOff else { return nil }
        var p = beginOff
        let pyLen = Int(byte(d, p)); p += 1
        guard p + pyLen + 2 <= endOff else { return nil }
        let syllable = str(d, p, pyLen); p += pyLen
        let charCount = Int(u16(d, p)); p += 2
        return (syllable, p, endOff, charCount)
    }

    /// 单字候选：某音节下按字频降序的单字
    func singleChars(for syllable: String) -> [(char: String, freq: UInt32)] {
        ensureSingle()
        guard let d = singleData, singleCount > 0 else { return [] }
        var lo = 0
        var hi = singleCount
        while lo < hi {
            let mid = (lo + hi) / 2
            guard let layout = singleEntryLayout(at: mid) else { break }
            if layout.syllable < syllable {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        guard lo < singleCount, let layout = singleEntryLayout(at: lo), layout.syllable == syllable else {
            return []
        }
        var p = layout.bodyStart
        var out: [(char: String, freq: UInt32)] = []
        out.reserveCapacity(layout.charCount)
        for _ in 0..<layout.charCount {
            guard p < layout.end else { break }
            let chLen = Int(byte(d, p)); p += 1
            guard p + chLen + 4 <= layout.end else { break }
            let ch = str(d, p, chLen); p += chLen
            let freq = u32(d, p); p += 4
            out.append((ch, freq))
        }
        return out
    }

    /// 合法音节表 + 权重（该音节下单字词频总和取对数，用于切分与九宫格展开打分）
    func syllables() -> [(syllable: String, weight: Double)] {
        if let cached = syllableWeights { return cached }
        ensureSingle()
        var out: [(syllable: String, weight: Double)] = []
        guard let d = singleData else {
            syllableWeights = []
            return []
        }
        for index in 0..<singleCount {
            guard let layout = singleEntryLayout(at: index) else { continue }
            var p = layout.bodyStart
            var total: Double = 0
            for _ in 0..<layout.charCount {
                guard p < layout.end else { break }
                let chLen = Int(byte(d, p)); p += 1
                guard p + chLen + 4 <= layout.end else { break }
                p += chLen
                total += Double(u32(d, p))
                p += 4
            }
            out.append((layout.syllable, log(1 + total)))
        }
        syllableWeights = out
        return out
    }

    func validSyllables() -> Set<String> {
        if let cached = syllableSetCache { return cached }
        let set = Set(syllables().map { $0.syllable })
        syllableSetCache = set
        return set
    }
}
