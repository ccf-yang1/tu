import Foundation

enum IMEInputMode: Equatable {
    case chinese9
    case chinese26
    case english
    case symbols
}

/// 输入法状态：组合串、候选、翻页、中英/符号切换、选拼音过滤。纯逻辑，不依赖 UIKit。
final class IMEState {
    let engine: PinyinEngine
    private(set) var mode: IMEInputMode = .chinese9
    private(set) var lastLettersMode: IMEInputMode = .chinese9
    private var modeBeforeSymbols: IMEInputMode = .chinese9
    private(set) var composing: String = ""
    /// 当前展示的候选（可能是经「选拼音」过滤后的）
    private(set) var candidates: [Candidate] = []
    /// 未过滤的全部候选，供「选拼音」列出可选拼音
    private var allCandidates: [Candidate] = []
    private(set) var pinyinFilter: String?
    /// 左侧拼音栏强制的首音节（如 min / nin / mi / ni）
    private(set) var forcedFirstSyllable: String?
    /// 当前最佳切分的音节列表
    private(set) var bestSegmentation: [String] = []
    /// 用户手动选定的整串音节（逐音节选拼音 / 选分词后固定，覆盖整个 composing 数字串）
    private(set) var selectedSegmentation: [String]?
    /// 当前最佳切分的拼音显示串（带 '），如 min's'lu'hu...
    private(set) var segmentedText: String = ""
    private(set) var page: Int = 0
    let pageSize = 5
    var capsLocked = false
    private(set) var punctuation = "，"

    init(engine: PinyinEngine = PinyinEngine()) {
        self.engine = engine
    }

    var isChinese: Bool { mode == .chinese9 || mode == .chinese26 }
    var hasComposition: Bool { isChinese && !composing.isEmpty }
    /// 26 键中文模式下候选条最前面显示「原串」格子，点一下直接上屏字母
    var showsRawCell: Bool { mode == .chinese26 && !composing.isEmpty }
    var pageCount: Int { max(1, (candidates.count + pageSize - 1) / pageSize) }

    var pageCandidates: [Candidate] {
        guard !candidates.isEmpty else { return [] }
        let start = min(page * pageSize, candidates.count)
        let end = min(start + pageSize, candidates.count)
        return Array(candidates[start..<end])
    }

    /// 顶栏显示（输入框里打出来的拼写）：9 键显示带 ' 的音节切分，如 min's'lu'hu's'lo'g'ni'mo
    var compositionDisplay: String {
        switch mode {
        case .chinese9:
            return segmentedText
        case .chinese26:
            return composing
        default:
            return ""
        }
    }

    /// 左侧拼音栏：当前数字串前缀能匹配的合法音节（min / nin / mi / ni）
    var firstSyllableOptions: [String] {
        guard mode == .chinese9, !composing.isEmpty else { return [] }
        return engine.firstSyllableOptions(digits: composing, limit: 5)
    }

    /// 「选拼音」面板：整串的多种切分（最多 8 个）
    var pinyinOptions: [String] {
        guard mode == .chinese9, !composing.isEmpty else { return [] }
        return engine.segmentationOptions(digits: composing, limit: 8)
    }

    /// 顶栏可点选的音节序列：手动选过就按选定切分，否则按当前最佳切分；切不开时整串作为一个块
    var displaySyllables: [String] {
        guard mode == .chinese9, !composing.isEmpty else { return [] }
        if let selected = selectedSegmentation, !selected.isEmpty, selected.joined().count == composing.count {
            return selected
        }
        if !segmentedText.isEmpty {
            let parts = segmentedText.split(separator: "'").map(String.init)
            if !parts.isEmpty, parts.joined().count == composing.count, !parts.contains(where: { $0.contains(where: { $0 >= "2" && $0 <= "9" }) }) {
                return parts
            }
        }
        if !bestSegmentation.isEmpty, bestSegmentation.joined().count == composing.count {
            return bestSegmentation
        }
        return [composing]
    }

    /// 第 index 个音节在当前数字编码下可选的其它音节（如 426 → hao / gao / kao / lao …）
    func syllableAlternatives(at index: Int) -> [String] {
        guard mode == .chinese9, hasComposition else { return [] }
        let path = displaySyllables
        guard path.indices.contains(index), path.count > 1 || path[0] != composing else { return [] }
        let start = path[0..<index].reduce(0) { $0 + $1.count }
        let length = path[index].count
        let chars = Array(composing)
        guard length > 0, start + length <= chars.count else { return [] }
        let code = String(chars[start..<(start + length)])
        return engine.syllableOptions(forDigits: code, limit: 16)
    }

    // MARK: - Mode

    func setMode(_ newMode: IMEInputMode) {
        if newMode == .chinese9 || newMode == .chinese26 { lastLettersMode = newMode }
        mode = newMode
        capsLocked = false
        clearComposition()
    }

    /// 中 / 英切换：中文（9 键 / 26 键）→ 英文 QWERTY；英文 → 上次的中文键盘
    func toggleLanguage() {
        if isChinese {
            setMode(.english)
        } else if mode == .english {
            setMode(lastLettersMode)
        }
    }

    /// 9 键 ↔ 26 键拼音（英文模式下回 9 键）
    func toggleChineseLayout() {
        if mode == .chinese9 {
            setMode(.chinese26)
        } else if mode == .chinese26 {
            setMode(.chinese9)
        } else if mode == .english {
            setMode(.chinese9)
        }
    }

    /// 回九宫格
    func switchToNineKey() {
        setMode(.chinese9)
    }

    func toggleSymbols() {
        if mode == .symbols {
            mode = modeBeforeSymbols
            clearComposition()
        } else {
            modeBeforeSymbols = mode
            setMode(.symbols)
        }
    }

    func setPunctuation(_ value: String) {
        punctuation = value
    }

    // MARK: - Composition

    /// 组合串上限：支持长句输入（参考 Lovekey 可连续打一长串拼音）
    static let maxDigitComposition = 60
    static let maxLetterComposition = 96

    @discardableResult
    func appendDigit(_ digit: String) -> Bool {
        guard mode == .chinese9 else { return false }
        guard let ch = digit.first, ch >= "2", ch <= "9" else { return false }
        guard composing.count < Self.maxDigitComposition else { return false }
        composing.append(ch)
        pinyinFilter = nil
        forcedFirstSyllable = nil
        selectedSegmentation = nil
        recompute()
        return true
    }

    @discardableResult
    func appendLetter(_ letter: String) -> Bool {
        guard mode == .chinese26 else { return false }
        let lower = letter.lowercased()
        guard lower.count == 1, let ch = lower.first, ch.isASCII, ch >= "a", ch <= "z" else { return false }
        guard composing.count < Self.maxLetterComposition else { return false }
        composing.append(ch)
        pinyinFilter = nil
        selectedSegmentation = nil
        recompute()
        return true
    }

    private func recompute() {
        page = 0
        if mode == .chinese9 {
            bestSegmentation = engine.segmentationOptions(digits: composing, limit: 1).first
                .map { $0.split(separator: "'").map(String.init) } ?? []
            let preferred = selectedSegmentation.map { $0.joined(separator: "'") } ?? pinyinFilter
            allCandidates = engine.candidates(
                digits: composing,
                limit: 40,
                firstSyllable: forcedFirstSyllable,
                preferred: preferred
            )
            segmentedText = (selectedSegmentation ?? bestSegmentation).joined(separator: "'")
        } else if mode == .chinese26 {
            segmentedText = composing
            bestSegmentation = []
            allCandidates = engine.candidates(letters: composing, limit: 40)
        } else {
            segmentedText = ""
            bestSegmentation = []
            allCandidates = []
        }
        applyFilter()
        syncSegmentedTextFromBestCandidate()
    }

    /// 显示串跟随最佳候选的拼音切分（如 64426 首候选「你好」→ ni'hao）
    private func syncSegmentedTextFromBestCandidate() {
        guard mode == .chinese9 else { return }
        if let selected = selectedSegmentation, !selected.isEmpty {
            segmentedText = selected.joined(separator: "'")
            return
        }
        if let filter = pinyinFilter, !filter.isEmpty {
            segmentedText = filter
            return
        }
        if let first = candidates.first, !first.pinyin.isEmpty {
            let flat = first.pinyin.filter { $0 != "'" }
            if flat.count == composing.count {
                segmentedText = first.pinyin
            }
        }
    }

    private func applyFilter() {
        if let filter = pinyinFilter, !filter.isEmpty, mode == .chinese9 {
            let filtered = allCandidates.filter { $0.pinyin == filter }
            candidates = filtered.isEmpty ? allCandidates : filtered
        } else {
            candidates = allCandidates
        }
        page = min(page, max(0, pageCount - 1))
    }

    /// 「选拼音」：按某个整串切分固定拼音；传 nil 恢复自动切分
    func setPinyinFilter(_ value: String?) {
        guard mode == .chinese9, hasComposition else { return }
        if let value, !value.isEmpty {
            let parts = value.split(separator: "'").map(String.init)
            guard !parts.isEmpty, parts.joined().count == composing.count else { return }
            selectedSegmentation = parts
            pinyinFilter = value
            forcedFirstSyllable = nil
        } else {
            pinyinFilter = nil
            selectedSegmentation = nil
            forcedFirstSyllable = nil
        }
        recomputeOrdered()
    }

    /// 左侧拼音栏：选择首音节（传 nil 取消强制）
    func setFirstSyllable(_ syllable: String?) {
        guard mode == .chinese9, hasComposition else { return }
        forcedFirstSyllable = syllable
        if let syllable {
            let matched = engine.segmentationOptions(digits: composing, limit: 6, firstSyllable: syllable).first
            if let matched {
                let parts = matched.split(separator: "'").map(String.init)
                selectedSegmentation = parts
                pinyinFilter = parts.joined(separator: "'")
                forcedFirstSyllable = parts.first
            } else {
                selectedSegmentation = nil
                pinyinFilter = nil
            }
        } else {
            selectedSegmentation = nil
            pinyinFilter = nil
        }
        recomputeOrdered()
    }

    /// 逐音节选拼音：把第 index 个音节换成同数字编码的另一个音节，其余音节保持不变
    @discardableResult
    func selectSyllable(at index: Int, as syllable: String) -> Bool {
        guard mode == .chinese9, hasComposition else { return false }
        var path = displaySyllables
        guard path.indices.contains(index), path.count > 1 || path[0] != composing else { return false }
        guard T9Mapper.digits(for: syllable) == T9Mapper.digits(for: path[index]) else { return false }
        path[index] = syllable
        guard path.joined().count == composing.count else { return false }
        selectedSegmentation = path
        pinyinFilter = path.joined(separator: "'")
        forcedFirstSyllable = nil
        recomputeOrdered()
        return true
    }

    private func recomputeOrdered() {
        recompute()
    }

    @discardableResult
    func deleteCompositionCharacter() -> Bool {
        guard hasComposition, !composing.isEmpty else { return false }
        composing.removeLast()
        pinyinFilter = nil
        forcedFirstSyllable = nil
        selectedSegmentation = nil
        if composing.isEmpty {
            segmentedText = ""
            bestSegmentation = []
            allCandidates = []
            candidates = []
            page = 0
        } else {
            recompute()
        }
        return true
    }

    func clearComposition() {
        composing = ""
        candidates = []
        allCandidates = []
        pinyinFilter = nil
        forcedFirstSyllable = nil
        selectedSegmentation = nil
        bestSegmentation = []
        segmentedText = ""
        page = 0
    }

    func firstCandidate() -> Candidate? { candidates.first }

    func pickCandidate(atPageIndex index: Int) -> Candidate? {
        let items = pageCandidates
        guard items.indices.contains(index) else { return nil }
        let picked = items[index]
        engine.recordPick(picked.text)
        clearComposition()
        return picked
    }

    func commitFirstCandidate() -> Candidate? {
        guard let picked = candidates.first else { return nil }
        engine.recordPick(picked.text)
        clearComposition()
        return picked
    }

    @discardableResult
    func demoteCandidate(atPageIndex index: Int) -> Bool {
        let items = pageCandidates
        guard items.indices.contains(index) else { return false }
        engine.demote(items[index].text)
        let keepPage = page
        recomputeOrdered()
        page = min(keepPage, pageCount - 1)
        return true
    }

    func nextPage() {
        page = (page + 1) % pageCount
    }

    /// 放弃候选、直接上屏原始字母 / 数字
    func commitRaw() -> String? {
        guard hasComposition else { return nil }
        let raw = composing
        clearComposition()
        return raw
    }

    func flush() {
        engine.saveNow()
    }
}
