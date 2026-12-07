import Foundation

/// 纯 Foundation 的检索层：搜索、别名、标签筛选都在这里，方便在 Linux 上先做类型检查。
struct SearchEngine {
    let data: PulseData
    private let alias: [String: String]
    private let commonTags: Set<String>

    init(data: PulseData) {
        self.data = data
        self.alias = data.meta.tagAliases
        self.commonTags = Set(data.meta.tagGroups.flatMap { $0.tags })
    }

    // MARK: 归一化

    /// 小写、去声调、去首尾空白。拼音 fú mài 也就能被 "fu" 搜到。
    func normalize(_ text: String) -> String {
        let lowered = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let folded = lowered.applyingTransform(.stripDiacritics, reverse: false) ?? lowered
        return folded.replacingOccurrences(of: " ", with: "")
    }

    /// 按空格、逗号、顿号切词；每个词先过一遍口语别名。
    func tokens(_ query: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "，,、;；/"))
        return query
            .components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { alias[$0] ?? $0 }
    }

    var commonTagList: Set<String> { commonTags }

    // MARK: 搜索

    /// 少于 2 个字符不搜，避免「一」字命中全库。
    func search(_ query: String, limit: Int = 6) -> [SearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        let q = normalize(trimmed)
        let words = tokens(trimmed)
        var hits: [SearchHit] = []

        for pulse in data.pulses {
            var score = 0
            var matchedTags: [String] = []
            var matchedSymptoms: [String] = []

            let name = normalize(pulse.name)
            let bareName = name.replacingOccurrences(of: "脉", with: "")
            if name == q || bareName == q {
                score += 120
            } else if name.contains(q) || (!q.isEmpty && q.contains(bareName)) {
                score += 60
            }
            if normalize(pulse.pinyin).contains(q) { score += 50 }

            for word in words {
                let w = normalize(word)
                if w.isEmpty { continue }

                for tag in pulse.tags where normalize(tag) == w {
                    matchedTags.append(tag)
                    score += commonTags.contains(tag) ? 36 : 28
                }
                for symptom in pulse.symptoms where normalize(symptom).contains(w) {
                    matchedSymptoms.append(symptom)
                    score += 24
                }
                if normalize(pulse.main).contains(w) { score += 12 }
                if normalize(pulse.oneLine).contains(w) || normalize(pulse.feature).contains(w) { score += 8 }

                for pattern in pulse.patterns {
                    if normalize(pattern.name).contains(w) { score += 14 }
                    if normalize(pattern.signs).contains(w) { score += 10 }
                    if normalize(pattern.method).contains(w) { score += 6 }
                }
                for food in pulse.foods where normalize(food.forWhat).contains(w) {
                    score += 5
                }
            }

            if score > 0 {
                hits.append(SearchHit(pulse: pulse, score: score,
                                      matchedTags: unique(matchedTags),
                                      matchedSymptoms: unique(matchedSymptoms)))
            }
        }

        return hits
            .sorted {
                if $0.score == $1.score { return $0.pulse.order < $1.pulse.order }
                return $0.score > $1.score
            }
            .prefix(limit)
            .map { $0 }
    }

    private func unique(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in items where !seen.contains(item) {
            seen.insert(item)
            result.append(item)
        }
        return result
    }

    // MARK: 筛选

    /// 分类 + 标签（AND）筛选。标签为空时按分类浏览全部。
    func filter(group: String?, tags: Set<String>) -> [SearchHit] {
        data.pulses.compactMap { pulse in
            if let group, pulse.group != group { return nil }
            let pulseTags = Set(pulse.tags)
            guard tags.isSubset(of: pulseTags) else { return nil }
            return SearchHit(pulse: pulse, score: tags.count, matchedTags: Array(tags), matchedSymptoms: [])
        }
        .sorted { $0.pulse.order < $1.pulse.order }
    }

    func pulse(id: String) -> Pulse? {
        data.pulses.first { $0.id == id }
    }

    func group(id: String) -> PulseGroup? {
        data.groups.first { $0.id == id }
    }

    /// 相近脉里提到的脉名，用于详情页底部互相跳转。
    func neighbouringPulses(of pulse: Pulse, limit: Int = 3) -> [Pulse] {
        let text = pulse.diff
        return data.pulses
            .filter { $0.id != pulse.id && text.contains($0.name) }
            .prefix(limit)
            .map { $0 }
    }
}
