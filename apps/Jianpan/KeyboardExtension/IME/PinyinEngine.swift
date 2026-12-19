import Foundation
import Dispatch

struct Candidate: Equatable {
    let text: String
    let pinyin: String
    var score: Double
}

/// 拼音引擎：拼音串 / 数字串 → 候选词（音节切分 + 查表 + 打分 + 用户词频）。
/// 纯 Foundation；26 键按字母串、9 键按数字串各自展开，共用同一套词库与打分。
final class PinyinEngine {
    private let dict: DictStore
    private let defaults: UserDefaults?

    private var syllableWeight: [String: Double] = [:]
    private var syllableSet: Set<String> = []
    private var t9ToSyllables: [String: [String]] = [:]
    private var t9PrefixLetters: [String: [String]] = [:]
    /// 每多切一个音节扣一次 log(总频次)，避免两音节切分总是赢过单音节
    private var segmentPenalty: Double = 16

    private var userFreq: [String: Int] = [:]
    private var saveWorkItem: DispatchWorkItem?
    /// 候选结果小缓存：退格 / 重算同一组合串时直接命中，避免主线程重复查表
    private var candidateCache: [String: [Candidate]] = [:]
    private let maxCacheEntries = 64
    private let userFreqKey = "jianpan.ime.userfreq.v1"
    private let maxUserWords = 2000

    init(dict: DictStore = .shared, defaults: UserDefaults? = nil) {
        self.dict = dict
        self.defaults = defaults ?? (UserDefaults(suiteName: "group.com.jianpan.app") ?? .standard)
        loadUserFreq()
        buildTables()
    }

    // MARK: - Init tables

    private func buildTables() {
        let syllableItems = dict.syllables()
        let totalWeight = syllableItems.reduce(0.0) { $0 + exp($1.weight) }
        segmentPenalty = log(max(2.0, totalWeight))
        for item in syllableItems {
            syllableWeight[item.syllable] = item.weight
            syllableSet.insert(item.syllable)
            let code = T9Mapper.digits(for: item.syllable)
            t9ToSyllables[code, default: []].append(item.syllable)
            let letters = Array(item.syllable)
            let maxPrefix = min(letters.count, 5)
            if maxPrefix >= 1 {
                for len in 1...maxPrefix {
                    let prefix = String(letters[0..<len])
                    let codePrefix = T9Mapper.digits(for: prefix)
                    var list = t9PrefixLetters[codePrefix] ?? []
                    if !list.contains(prefix) {
                        list.append(prefix)
                        t9PrefixLetters[codePrefix] = list
                    }
                }
            }
        }
        for code in Array(t9ToSyllables.keys) {
            guard let list = t9ToSyllables[code] else { continue }
            t9ToSyllables[code] = list.sorted { weight($0) > weight($1) }
        }
        for code in Array(t9PrefixLetters.keys) {
            guard let list = t9PrefixLetters[code] else { continue }
            // 长前缀优先（信息量更大），同长按权重
            t9PrefixLetters[code] = list.sorted { a, b in
                if a.count != b.count { return a.count > b.count }
                return weight(a) > weight(b)
            }
        }
    }

    private func weight(_ syllable: String) -> Double {
        syllableWeight[syllable] ?? 0
    }

    // MARK: - Public candidates

    /// 26 键：字母串 → 候选（整句切词、整串精确词、单字、前缀补全）
    func candidates(letters raw: String, limit: Int = 30) -> [Candidate] {
        let letters = String(raw.lowercased().filter { $0.isASCII && $0 >= "a" && $0 <= "z" })
        guard !letters.isEmpty else { return [] }
        let cacheKey = "l:\(letters):\(limit)"
        if let cached = candidateCache[cacheKey] { return cached }
        let capped = String(letters.prefix(64))

        var results: [Candidate] = []
        let segs = segment(capped, maxPaths: 3)
        for (idx, seg) in segs.enumerated() {
            if seg.count >= 3, idx < 2 {
                // 整句：按音节序列做词级 DP，拼出可直接上屏的整句候选
                addSentence(syllables: seg, results: &results, scoreBase: 2.4 + 0.15 * Double(seg.count))
            }
            addExact(segments: seg, results: &results, exactBonus: 2.4)
        }
        // 前缀补全：即使最后一节还没拼完整（nih / niha）也能出词
        if capped.count >= 2, capped.count <= 24 {
            addPrefix(flat: capped, results: &results, limit: 10, scoreBase: 1.25)
        }
        let out = finalize(results, limit: limit)
        storeCache(cacheKey, out)
        return out
    }

    /// 9 键：数字串 → 候选（数字串展开为合法音节序列 → 整句 / 整词 / 尾部未完成音节前缀）
    func candidates(digits raw: String, limit: Int = 30) -> [Candidate] {
        let digits = String(raw.filter { $0 >= "2" && $0 <= "9" }.prefix(48))
        guard !digits.isEmpty else { return [] }
        let cacheKey = "d:\(digits):\(limit)"
        if let cached = candidateCache[cacheKey] { return cached }
        let chars = Array(digits)
        let n = chars.count

        var states = Array(repeating: [(score: Double, syllables: [String])](), count: n + 1)
        states[0] = [(0, [])]
        let maxStatesPerSlot = 24
        for i in 0..<n {
            guard !states[i].isEmpty else { continue }
            if states[i].count > 12 {
                states[i].sort { $0.score > $1.score }
                states[i] = Array(states[i].prefix(6))
            }
            let maxLen = min(6, n - i)
            for len in 1...maxLen {
                let code = String(chars[i..<(i + len)])
                guard let syls = t9ToSyllables[code], !syls.isEmpty else { continue }
                let target = i + len
                for syl in syls.prefix(3) {
                    let w = weight(syl)
                    let add = w - segmentPenalty - 0.35
                    for st in states[i] {
                        guard states[target].count < maxStatesPerSlot else { break }
                        states[target].append((st.score + add, st.syllables + [syl]))
                    }
                    if states[target].count >= maxStatesPerSlot { break }
                }
            }
        }

        var results: [Candidate] = []
        var complete = states[n]
        complete.sort { $0.score > $1.score }
        var seenKeys = Set<String>()
        var used = 0
        for st in complete {
            let key = st.syllables.joined(separator: "'")
            guard seenKeys.insert(key).inserted else { continue }
            let bonus = 2.4 + 0.15 * Double(st.syllables.count)
            if st.syllables.count >= 3, used < 3 {
                addSentence(syllables: st.syllables, results: &results, scoreBase: bonus)
            }
            addExact(segments: st.syllables, results: &results, exactBonus: bonus)
            let flat = st.syllables.joined()
            if used < 2, flat.count >= 2, flat.count <= 12 {
                addPrefix(flat: flat, results: &results, limit: 8, scoreBase: 1.25)
            }
            used += 1
            if used >= 6 { break }
        }

        // 尾部未完成音节：digits[pos...] 只是某个音节数字编码的前缀
        if n >= 2 {
            for pos in max(1, n - 5)..<n {
                let remaining = n - pos
                guard remaining <= 5, !states[pos].isEmpty else { continue }
                let partialCode = String(chars[pos..<n])
                guard let variants = t9PrefixLetters[partialCode], !variants.isEmpty else { continue }
                var baseStates = states[pos]
                if baseStates.count > 4 {
                    baseStates.sort { $0.score > $1.score }
                    baseStates = Array(baseStates.prefix(2))
                }
                for st in baseStates {
                    let prevFlat = st.syllables.joined()
                    for variant in variants.prefix(3) {
                        let flat = prevFlat + variant
                        guard flat.count <= 24 else { continue }
                        addPrefix(
                            flat: flat,
                            results: &results,
                            limit: 4,
                            scoreBase: 1.15 + 0.08 * st.score
                        )
                    }
                }
            }
        }
        let out = finalize(results, limit: limit)
        storeCache(cacheKey, out)
        return out
    }

    private func storeCache(_ key: String, _ value: [Candidate]) {
        if candidateCache.count >= maxCacheEntries { candidateCache.removeAll(keepingCapacity: true) }
        candidateCache[key] = value
    }

    /// 音节序列 → 整句候选：dp 选择词频最高的分词组合并拼成文本
    private func addSentence(syllables: [String], results: inout [Candidate], scoreBase: Double) {
        let n = syllables.count
        guard n >= 2, n <= 24 else { return }
        var dp: [(score: Double, text: String)?] = Array(repeating: nil, count: n + 1)
        dp[0] = (0, "")
        for i in 0..<n {
            guard let cur = dp[i] else { continue }
            let maxJ = min(n, i + 4)
            for j in (i + 1)...maxJ {
                let key = syllables[i..<j].joined(separator: "'")
                let isSingle = (j == i + 1)
                let words = dict.lookup(key: key, limit: isSingle ? 4 : 3)
                if !words.isEmpty {
                    for word in words.prefix(isSingle ? 3 : 2) {
                        let add = 0.35 * log1p(Double(word.freq)) + 0.2 * Double(j - i - 1)
                        let score = cur.score + add
                        if dp[j] == nil || dp[j]!.score < score {
                            dp[j] = (score, cur.text + word.word)
                        }
                    }
                } else if isSingle, let ch = dict.singleChars(for: syllables[i]).first {
                    let score = cur.score + 0.3 * log1p(Double(ch.freq))
                    if dp[j] == nil || dp[j]!.score < score {
                        dp[j] = (score, cur.text + ch.char)
                    }
                }
            }
        }
        guard let best = dp[n], !best.text.isEmpty else { return }
        let count = syllables.joined().count
        let score = scoreBase + best.score - 0.03 * Double(count) - segmentPenalty * 0.02
        results.append(Candidate(
            text: best.text,
            pinyin: syllables.joined(separator: "'"),
            score: score
        ))
    }

    // MARK: - Segmentation

    private func segment(_ letters: String, maxPaths: Int) -> [[String]] {
        let chars = Array(letters.prefix(64))
        let n = chars.count
        guard n > 0 else { return [] }
        var states = Array(repeating: [(score: Double, path: [String])](), count: n + 1)
        states[0] = [(0, [])]
        for i in 0..<n {
            guard !states[i].isEmpty else { continue }
            if states[i].count > 8 {
                states[i].sort { $0.score > $1.score }
                states[i] = Array(states[i].prefix(4))
            }
            let maxLen = min(6, n - i)
            for len in 1...maxLen {
                let syl = String(chars[i..<(i + len)])
                guard syllableSet.contains(syl) else { continue }
                let add = weight(syl) - segmentPenalty - 0.35
                for st in states[i] {
                    states[i + len].append((st.score + add, st.path + [syl]))
                }
            }
        }
        var end = states[n]
        end.sort { $0.score > $1.score }
        var seen = Set<String>()
        var out: [[String]] = []
        for item in end {
            let key = item.path.joined(separator: "'")
            guard seen.insert(key).inserted else { continue }
            out.append(item.path)
            if out.count >= maxPaths { break }
        }
        return out
    }

    // MARK: - Lookup helpers

    private func addExact(segments: [String], results: inout [Candidate], exactBonus: Double) {
        guard !segments.isEmpty else { return }
        if segments.count == 1 {
            let syl = segments[0]
            for item in dict.singleChars(for: syl).prefix(16) {
                results.append(Candidate(
                    text: item.char,
                    pinyin: syl,
                    score: exactBonus + 0.45 + 0.35 * log1p(Double(item.freq))
                ))
            }
        }
        let key = segments.joined(separator: "'")
        for word in dict.lookup(key: key, limit: 12) {
            results.append(Candidate(
                text: word.word,
                pinyin: word.pinyin,
                score: exactBonus + 0.45 * log1p(Double(word.freq))
            ))
        }
    }

    private func addPrefix(flat: String, results: inout [Candidate], limit: Int, scoreBase: Double) {
        guard flat.count >= 2 else { return }
        for word in dict.prefixTop(flat: flat, limit: limit) {
            results.append(Candidate(
                text: word.word,
                pinyin: word.pinyin,
                score: scoreBase + 0.4 * log1p(Double(word.freq))
            ))
        }
    }

    private func adjustedScore(_ candidate: Candidate) -> Double {
        var score = candidate.score - 0.025 * Double(candidate.text.count)
        let user = userFreq[candidate.text] ?? 0
        if user < 0 {
            score -= 100
        } else if user > 0 {
            score += min(Double(user), 30) * 0.35
        }
        return score
    }

    private func finalize(_ raw: [Candidate], limit: Int) -> [Candidate] {
        var best: [String: Candidate] = [:]
        best.reserveCapacity(min(raw.count, 128))
        for var item in raw where !item.text.isEmpty {
            item.score = adjustedScore(item)
            if let existing = best[item.text], existing.score >= item.score { continue }
            best[item.text] = item
        }
        return Array(best.values.sorted { $0.score > $1.score }.prefix(max(1, limit)))
    }

    // MARK: - User frequency

    func recordPick(_ text: String) {
        guard !text.isEmpty else { return }
        candidateCache.removeAll(keepingCapacity: true)
        let current = userFreq[text] ?? 0
        userFreq[text] = min(max(current, 0) + 1, 999)
        trimUserFreqIfNeeded()
        scheduleSave()
    }

    /// 长按候选：长期降权（负分），不再推荐
    func demote(_ text: String) {
        guard !text.isEmpty else { return }
        candidateCache.removeAll(keepingCapacity: true)
        userFreq[text] = -1
        scheduleSave()
    }

    private func trimUserFreqIfNeeded() {
        guard userFreq.count > maxUserWords else { return }
        let sorted = userFreq.sorted { a, b in
            let av = a.value < 0 ? Int.min : a.value
            let bv = b.value < 0 ? Int.min : b.value
            return av > bv
        }
        var kept: [String: Int] = [:]
        for (index, pair) in sorted.enumerated() where index < maxUserWords {
            kept[pair.key] = pair.value
        }
        userFreq = kept
    }

    private func loadUserFreq() {
        guard let raw = defaults?.string(forKey: userFreqKey),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: Int].self, from: data) else { return }
        userFreq = decoded
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
    }

    func saveNow() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        guard let defaults, let data = try? JSONEncoder().encode(userFreq),
              let raw = String(data: data, encoding: .utf8) else { return }
        defaults.set(raw, forKey: userFreqKey)
    }
}
