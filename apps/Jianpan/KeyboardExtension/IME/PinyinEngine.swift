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
    /// 音节切分打分：基于音节频次的 log 概率（归一化到最大权重附近），避免长串被迫切成极少数生僻长音节
    private var maxSyllableWeight: Double = 1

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
        maxSyllableWeight = syllableItems.map { $0.weight }.max() ?? 1
        let nonStandard: Set<String> = ["ng", "n", "m", "hm", "hng"]
        for item in syllableItems {
            syllableWeight[item.syllable] = item.weight
            guard !nonStandard.contains(item.syllable) else { continue }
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
        let capped = String(letters.prefix(96))

        var results: [Candidate] = []
        let segs = segmentLetters(capped, limit: 10)
        for (idx, seg) in segs.enumerated() {
            let base = 2.45 - 0.05 * Double(idx)
            if seg.count >= 2 {
                addSentenceVariants(syllables: seg, results: &results, scoreBase: base)
            }
            addExact(segments: seg, results: &results, exactBonus: base - 0.1)
        }
        // 尾部未完成音节前缀（nih / niha）：按最后一个合法位置补全
        if capped.count >= 2 {
            addLetterTailCompletions(capped, results: &results)
        }
        let out = finalize(results, limit: limit)
        storeCache(cacheKey, out)
        return out
    }

    /// 9 键：数字串 → 候选（多切分 → 整句 / 整词 / 单字 / 尾部补全）
    /// - Parameters:
    ///   - firstSyllable: 左侧拼音栏强制首音节（如 min / nin / mi / ni）
    ///   - preferred: 「选拼音」指定的整串切分（syllables joined "'"）
    func candidates(digits raw: String, limit: Int = 30, firstSyllable: String? = nil, preferred: String? = nil) -> [Candidate] {
        let digits = String(raw.filter { $0 >= "2" && $0 <= "9" }.prefix(96))
        guard !digits.isEmpty else { return [] }
        let cacheKey = "d:\(digits):\(limit):\(firstSyllable ?? "-"):\(preferred ?? "-")"
        if let cached = candidateCache[cacheKey] { return cached }
        let chars = Array(digits)

        // 用户逐音节 / 整串选定的拼音：只按选定切分算候选（如选定 mi'hao 就出 mi'hao 的候选）
        var segs: [[String]]
        var lockedPreferred = false
        if let preferred, !preferred.isEmpty {
            let pref = preferred.split(separator: "'").map(String.init)
            if !pref.isEmpty, pref.joined().count == digits.count {
                segs = [pref]
                lockedPreferred = true
            } else {
                segs = segmentDigits(chars, limit: 12, firstSyllable: firstSyllable)
            }
        } else {
            segs = segmentDigits(chars, limit: 12, firstSyllable: firstSyllable)
        }

        var results: [Candidate] = []
        for (idx, seg) in segs.enumerated() {
            let base = 2.55 - 0.02 * Double(idx)
            if seg.count >= 2 {
                addSentenceVariants(syllables: seg, results: &results, scoreBase: base, maxVariants: lockedPreferred ? 6 : 2)
            }
            addExact(segments: seg, results: &results, exactBonus: base - 0.08)
        }

        if !lockedPreferred {
            // 前缀补全（已输入完整音节但没选词：niha → 你好…）
            for seg in segs.prefix(3) {
                let flat = seg.joined()
                if seg.count < 6, flat.count >= 2, flat.count <= 14 {
                    addPrefix(flat: flat, results: &results, limit: 8, scoreBase: 1.9)
                }
            }
            // 尾部未完成音节：digits[pos...] 只是某个音节数字编码的前缀
            addDigitTailCompletions(chars, segs: segs, results: &results)
        }

        let out = finalize(results, limit: limit)
        storeCache(cacheKey, out)
        return out
    }

    /// 某个数字编码（426）可对应的全部合法音节（按权重排序），用于逐音节选拼音
    func syllableOptions(forDigits code: String, limit: Int = 16) -> [String] {
        guard let list = t9ToSyllables[code] else { return [] }
        return Array(list.prefix(max(1, limit)))
    }

    /// 整串切分选项（「选拼音」列表），如 min's'lu'hu's'lo'g'ni'mo
    func segmentationOptions(digits raw: String, limit: Int = 8, firstSyllable: String? = nil) -> [String] {
        let digits = String(raw.filter { $0 >= "2" && $0 <= "9" }.prefix(96))
        guard !digits.isEmpty else { return [] }
        let segs = segmentDigits(Array(digits), limit: limit, firstSyllable: firstSyllable)
        return segs.map { $0.joined(separator: "'") }
    }

    /// 左侧拼音栏：按当前数字串前缀可匹配的合法音节（最多 6 个）
    func firstSyllableOptions(digits raw: String, limit: Int = 6) -> [String] {
        let digits = String(raw.filter { $0 >= "2" && $0 <= "9" }.prefix(96))
        guard !digits.isEmpty else { return [] }
        let chars = Array(digits)
        var found: [(String, Double)] = []
        var seen = Set<String>()
        for len in 1...min(6, chars.count) {
            let code = String(chars[0..<len])
            guard let list = t9ToSyllables[code] else { continue }
            for syl in list.prefix(4) where seen.insert(syl).inserted {
                found.append((syl, weight(syl)))
            }
        }
        found.sort { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.count < b.0.count
        }
        return found.prefix(limit).map { $0.0 }
    }

    private func storeCache(_ key: String, _ value: [Candidate]) {
        if candidateCache.count >= maxCacheEntries { candidateCache.removeAll(keepingCapacity: true) }
        candidateCache[key] = value
    }

    /// 音节切分代价：偏向常见音节 + 轻微音节数惩罚（保证长串也能保留多种切分）
    private func syllableCost(_ syllable: String) -> Double {
        let normalized = max(0, maxSyllableWeight - weight(syllable))
        return -(0.38 + min(1.8, normalized * 0.11)) - 0.12
    }

    // MARK: - Segmentation

    private func segmentDigits(_ chars: [Character], limit: Int, firstSyllable: String?) -> [[String]] {
        let n = chars.count
        guard n > 0 else { return [] }
        var states = Array(repeating: [(score: Double, sylls: [String])](), count: n + 1)
        states[0] = [(0, [])]
        let maxStatesPerSlot = 80
        for i in 0..<n {
            guard !states[i].isEmpty else { continue }
            if states[i].count > 28 {
                states[i].sort { $0.score > $1.score }
                states[i] = Array(states[i].prefix(24))
            }
            for len in 1...min(6, n - i) {
                let code = String(chars[i..<(i + len)])
                guard let options = t9ToSyllables[code], !options.isEmpty else { continue }
                let target = i + len
                for syl in options.prefix(8) {
                    if i == 0, let firstSyllable, syl != firstSyllable { continue }
                    let add = syllableCost(syl)
                    for st in states[i] {
                        if states[target].count >= maxStatesPerSlot { break }
                        states[target].append((st.score + add, st.sylls + [syl]))
                    }
                }
            }
        }
        return diversify(paths: states[n], limit: limit)
    }

    private func segmentLetters(_ letters: String, limit: Int) -> [[String]] {
        let chars = Array(letters)
        let n = chars.count
        guard n > 0 else { return [] }
        var states = Array(repeating: [(score: Double, sylls: [String])](), count: n + 1)
        states[0] = [(0, [])]
        let maxStatesPerSlot = 72
        for i in 0..<n {
            guard !states[i].isEmpty else { continue }
            if states[i].count > 24 {
                states[i].sort { $0.score > $1.score }
                states[i] = Array(states[i].prefix(18))
            }
            for len in 1...min(6, n - i) {
                let syl = String(chars[i..<(i + len)])
                guard syllableSet.contains(syl) else { continue }
                let add = syllableCost(syl)
                let target = i + len
                for st in states[i] {
                    if states[target].count >= maxStatesPerSlot { break }
                    states[target].append((st.score + add, st.sylls + [syl]))
                }
            }
        }
        return diversify(paths: states[n], limit: limit)
    }

    /// 去重 + 保证不同音节数各保留一条（长串不会只剩少数生僻长音节切分）
    private func diversify(paths: [(score: Double, sylls: [String])], limit: Int) -> [[String]] {
        let sorted = paths.sorted { $0.score > $1.score }
        var out: [[String]] = []
        var seen = Set<String>()
        var seenCounts = Set<Int>()
        for item in sorted {
            let key = item.sylls.joined(separator: "'")
            guard seen.insert(key).inserted else { continue }
            if !seenCounts.contains(item.sylls.count) {
                seenCounts.insert(item.sylls.count)
                out.append(item.sylls)
                if out.count >= limit { break }
            }
        }
        if out.count < limit {
            for item in sorted {
                let key = item.sylls.joined(separator: "'")
                guard !out.contains(where: { $0.joined(separator: "'") == key }) else { continue }
                out.append(item.sylls)
                if out.count >= limit { break }
            }
        }
        return out
    }

    // MARK: - Sentence

    /// 音节序列 → 多个整句候选（词级 beam DP，保留最优 + 若干备选）
    private func addSentenceVariants(syllables: [String], results: inout [Candidate], scoreBase: Double, maxVariants: Int = 2) {
        let n = syllables.count
        guard n >= 2, n <= 40 else { return }
        var dp = Array(repeating: [(score: Double, text: String)](), count: n + 1)
        dp[0] = [(0, "")]
        for i in 0..<n {
            guard !dp[i].isEmpty else { continue }
            if dp[i].count > 4 {
                dp[i].sort { $0.score > $1.score }
                dp[i] = Array(dp[i].prefix(3))
            }
            let maxJ = min(n, i + 4)
            for j in (i + 1)...maxJ {
                let key = syllables[i..<j].joined(separator: "'")
                let isSingle = (j == i + 1)
                var options: [(text: String, add: Double)] = []
                if isSingle {
                    // 单音节优先按单字表打分；多字词组命中时给词组加权
                    let words = dict.lookup(key: key, limit: 3)
                    for w in words.prefix(2) where w.word.count >= 2 {
                        options.append((w.word, 0.45 * log1p(Double(w.freq)) + 0.6))
                    }
                    if options.isEmpty {
                        for ch in dict.singleChars(for: syllables[i]).prefix(3) {
                            options.append((ch.char, 0.24 * log1p(Double(ch.freq))))
                        }
                    }
                } else {
                    for w in dict.lookup(key: key, limit: 3).prefix(2) {
                        // 词组命中要明显强于「生僻同音字凑句」，否则长句会被高频单字组合带偏
                        let bonus = 1.9 + 0.95 * Double(j - i)
                        options.append((w.word, 0.45 * log1p(Double(w.freq)) + bonus))
                    }
                    // 多音节段没命中词时，拆成单字兜底（由 DP 后续自然补齐）
                    if options.isEmpty {
                        var text = ""
                        var add = 0.0
                        var ok = true
                        for idx in i..<j {
                            if let ch = dict.singleChars(for: syllables[idx]).first {
                                text += ch.char
                                add += 0.24 * log1p(Double(ch.freq))
                            } else {
                                ok = false
                                break
                            }
                        }
                        if ok, !text.isEmpty { options.append((text, add)) }
                    }
                }
                guard !options.isEmpty else { continue }
                for st in dp[i] {
                    for opt in options {
                        let candidate = (score: st.score + opt.add, text: st.text + opt.text)
                        if dp[j].count < 12 {
                            dp[j].append(candidate)
                        } else if let worst = dp[j].indices.min(by: { dp[j][$0].score < dp[j][$1].score }),
                                  dp[j][worst].score < candidate.score {
                            dp[j][worst] = candidate
                        }
                    }
                }
            }
        }
        guard !dp[n].isEmpty else { return }
        dp[n].sort { $0.score > $1.score }
        var seen = Set<String>()
        var rank = 0
        for item in dp[n] where rank < max(1, maxVariants) {
            guard seen.insert(item.text).inserted else { continue }
            // 按平均字频打分（不按总长累加），避免「多音节生僻字」靠字数压过高频词
            let avg = item.score / Double(max(1, item.text.count))
            let lengthBonus = 0.2 * Double(max(0, min(8, syllables.count) - 2))
            let score = scoreBase + 1.15 * avg + lengthBonus - 0.06 * Double(rank)
            results.append(Candidate(
                text: item.text,
                pinyin: syllables.joined(separator: "'"),
                score: score
            ))
            rank += 1
        }
    }

    // MARK: - Tail completion

    private func addDigitTailCompletions(_ chars: [Character], segs: [[String]], results: inout [Candidate]) {
        let n = chars.count
        guard n >= 2 else { return }
        // 优先使用最佳切分；若整串无法完整切分（如末尾落在 5/7/9），退回最长可切分前缀
        let bestSeg = segs.first
        var baseSeg: [String] = []
        var baseFlat = ""
        var usedDigits = 0
        if let bestSeg {
            baseSeg = bestSeg
            baseFlat = bestSeg.joined()
            usedDigits = baseFlat.count
        }
        if usedDigits == 0 {
            // 找最长可完整切分的前缀（只回看末尾 6 位，避免长串反复 DP）
            let lower = max(1, n - 6)
            outer: for cut in stride(from: n - 1, through: lower, by: -1) {
                let prefixDigits = Array(chars[0..<cut])
                let segsPrefix = segmentDigits(prefixDigits, limit: 1, firstSyllable: nil)
                if let first = segsPrefix.first {
                    baseSeg = first
                    baseFlat = first.joined()
                    usedDigits = cut
                    break outer
                }
            }
        }
        guard !baseFlat.isEmpty, usedDigits < n else { return }
        let tailCode = String(chars[usedDigits..<n])
        guard let variants = t9PrefixLetters[tailCode], !variants.isEmpty else { return }
        for variant in variants.prefix(4) {
            let flat = baseFlat + variant
            guard flat.count <= 30 else { continue }
            addPrefix(flat: flat, results: &results, limit: 6, scoreBase: 2.2)
            // 完整句子 + 未完成尾音节的补全词
            if baseSeg.count >= 2, baseSeg.count <= 12 {
                let syls = baseSeg + [variant]
                addSentenceVariants(syllables: syls, results: &results, scoreBase: 2.0)
            }
        }
        // 最后一节可能还没输完（646 也可能是 6464 的前缀）：仅对较短输入做，避免拖慢
        guard n <= 9 else { return }
        var total = 0
        var prefixSylls: [String] = []
        for syl in baseSeg {
            if usedDigits < n, total >= usedDigits - (n - usedDigits) { break }
            prefixSylls.append(syl)
            total += syl.count
        }
        guard total == usedDigits, total < n else { return }
        let tail2 = String(chars[total..<n])
        guard let variants2 = t9PrefixLetters[tail2], !variants2.isEmpty else { return }
        let prefixFlat = prefixSylls.joined()
        for variant in variants2.prefix(3) {
            let flat = prefixFlat + variant
            guard flat.count <= 24 else { continue }
            addPrefix(flat: flat, results: &results, limit: 4, scoreBase: 1.8)
        }
    }

    private func addLetterTailCompletions(_ letters: String, results: inout [Candidate]) {
        let chars = Array(letters)
        let n = chars.count
        guard n >= 2 else { return }
        for pos in max(1, n - 6)..<n {
            let prefix = String(chars[0..<pos])
            let tail = String(chars[pos..<n])
            // 如果 prefix 本身能完整切分，尝试把尾字母补成音节
            var prefixFlat = ""
            var bestScore = -Double.infinity
            for seg in segmentLetters(prefix, limit: 4) {
                let sc = seg.reduce(0.0) { $0 + syllableCost($1) }
                if sc > bestScore {
                    bestScore = sc
                    prefixFlat = seg.joined()
                }
            }
            guard !prefixFlat.isEmpty else { continue }
            // 尾字母可能是某个音节的前缀
            let candidatesSyl = syllableSet.filter { $0.hasPrefix(tail) }.sorted { weight($0) > weight($1) }.prefix(3)
            for syl in candidatesSyl {
                let flat = prefixFlat + syl
                guard flat.count <= 26 else { continue }
                addPrefix(flat: flat, results: &results, limit: 4, scoreBase: 1.9)
            }
        }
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
        let wordBonus = segments.count > 1 ? 0.7 : 0.0
        for word in dict.lookup(key: key, limit: 12) {
            results.append(Candidate(
                text: word.word,
                pinyin: word.pinyin,
                score: exactBonus + 0.45 * log1p(Double(word.freq)) + wordBonus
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
