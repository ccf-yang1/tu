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

    /// 候选条左上的拼音提示：9 键显示首候选拼音（如 ni'hao）；26 键由「原串」格承担
    var compositionDisplay: String {
        switch mode {
        case .chinese9:
            if let first = candidates.first, !first.pinyin.isEmpty { return first.pinyin }
            return pinyinFilter ?? ""
        default:
            return ""
        }
    }

    /// 「选拼音」面板可选的不同拼音（按候选顺序去重，最多 12 个）
    var pinyinOptions: [String] {
        guard mode == .chinese9, !composing.isEmpty else { return [] }
        var seen = Set<String>()
        var out: [String] = []
        for item in allCandidates where !item.pinyin.isEmpty {
            // 只列拼写长度与输入数字串一致（完整音节）的拼音，避免把补全出来的长词拼音混进来
            let flat = item.pinyin.filter { $0 != "'" }
            guard flat.count == composing.count else { continue }
            if seen.insert(item.pinyin).inserted {
                out.append(item.pinyin)
                if out.count >= 8 { break }
            }
        }
        return out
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

    /// 组合串上限：防止一直不选候选时无限膨胀（超过后提示先选一个）
    static let maxDigitComposition = 32
    static let maxLetterComposition = 48

    @discardableResult
    func appendDigit(_ digit: String) -> Bool {
        guard mode == .chinese9 else { return false }
        guard let ch = digit.first, ch >= "2", ch <= "9" else { return false }
        guard composing.count < Self.maxDigitComposition else { return false }
        composing.append(ch)
        pinyinFilter = nil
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
        recompute()
        return true
    }

    private func recompute() {
        page = 0
        if mode == .chinese9 {
            allCandidates = engine.candidates(digits: composing, limit: 40)
        } else if mode == .chinese26 {
            allCandidates = engine.candidates(letters: composing, limit: 40)
        } else {
            allCandidates = []
        }
        applyFilter()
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

    /// 「选拼音」：按某个拼音切分过滤候选；传 nil 恢复全部
    func setPinyinFilter(_ value: String?) {
        guard mode == .chinese9, hasComposition else { return }
        pinyinFilter = value
        page = 0
        applyFilter()
    }

    @discardableResult
    func deleteCompositionCharacter() -> Bool {
        guard hasComposition, !composing.isEmpty else { return false }
        composing.removeLast()
        pinyinFilter = nil
        if composing.isEmpty {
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
        let keepFilter = pinyinFilter
        recompute()
        pinyinFilter = keepFilter
        applyFilter()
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
