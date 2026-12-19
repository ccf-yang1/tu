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
        for (code, list) in t9ToSyllables {
            t9ToSyllables[code] = list.sorted { weight($0) > weight($1) }
        }
        for (code, list) in t9PrefixLetters {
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

    /// 26 键：字母串 → 候选（含整串精确词、单字、前缀补全）
    func candidates(letters raw: String, limit: Int = 30) -> [Candidate] {
        let letters = String(raw.lowercased().filter { $0.isASCII && $0 >= "a" && $0 <= "z" })
        guard !letters.isEmpty else { return [] }
        var results: [Candidate] = []
        let segs = segment(letters, maxPaths: 3)
        for seg in segs {
            addExact(segments: seg, results: &results, exactBonus: 2.4)
        }
        // 前缀补全：即使最后一节还没拼完整（nih / niha）也能出词
        if letters.count >= 2 {
            addPrefix(flat: letters, results: &results, limit: 10, scoreBase: 1.25)
        }
        return finalize(results, limit: limit)
    }

    /// 9 键：数字串 → 候选（数字串展开为合法音节序列 + 尾部未完成音节的字母前缀）
    func candidates(digits raw: String, limit: Int = 30) -> [Candidate] {
        let digits = String(raw.filter { $0 >= "2" && $0 <= "9" })
        guard !digits.isEmpty else { return [] }
        let chars = Array(digits)
        let n = chars.count

        var states = Array(repeating: [(score: Double, syllables: [String])](), count: n + 1)
        states[0] = [(0, [])]
        for i in 0..<n {
            guard !states[i].isEmpty else { continue }
            if states[i].count > 8 {
                states[i].sort { $0.score > $1.score }
                states[i] = Array(states[i].prefix(5))
            }
            let maxLen = min(6, n - i)
            for len in 1...maxLen {
                let code = String(chars[i..<(i + len)])
                guard let syls = t9ToSyllables[code], !syls.isEmpty else { continue }
                for syl in syls.prefix(3) {
                    let w = weight(syl)
                    let add = w - segmentPenalty - 0.35
                    for st in states[i] {
                        states[i + len].append((st.score + add, st.syllables + [syl]))
                    }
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
            addExact(segments: st.syllables, results: &results, exactBonus: bonus)
            let flat = st.syllables.joined()
            if flat.count >= 2 {
                addPrefix(flat: flat, results: &results, limit: 8, scoreBase: 1.25)
            }
            used += 1
            if used >= 6 { break }
        }

        // 尾部未完成音节：digits[pos...] 只是某个音节数字编码的前缀
        if n >= 2 {
            for pos in 1..<n {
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
                    for variant in variants.prefix(5) {
                        addPrefix(
                            flat: prevFlat + variant,
                            results: &results,
                            limit: 4,
                            scoreBase: 1.15 + 0.08 * st.score
                        )
                    }
                }
            }
        }
        return finalize(results, limit: limit)
    }

    // MARK: - Segmentation

    private func segment(_ letters: String, maxPaths: Int) -> [[String]] {
        let chars = Array(letters)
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
        let current = userFreq[text] ?? 0
        userFreq[text] = min(max(current, 0) + 1, 999)
        trimUserFreqIfNeeded()
        scheduleSave()
    }

    /// 长按候选：长期降权（负分），不再推荐
    func demote(_ text: String) {
        guard !text.isEmpty else { return }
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
