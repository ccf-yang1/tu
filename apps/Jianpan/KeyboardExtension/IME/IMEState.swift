import Foundation

enum IMEInputMode: Equatable {
    case chinese9
    case chinese26
    case english
    case symbols
}

/// 输入法状态：组合串、候选、翻页、中英/符号切换。纯逻辑，不依赖 UIKit。
final class IMEState {
    let engine: PinyinEngine
    private(set) var mode: IMEInputMode = .chinese9
    private(set) var lastLettersMode: IMEInputMode = .chinese9
    private var modeBeforeSymbols: IMEInputMode = .chinese9
    private(set) var composing: String = ""
    private(set) var candidates: [Candidate] = []
    private(set) var page: Int = 0
    let pageSize = 6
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

    /// 候选条左侧的组合串展示：26 键显示字母；9 键显示首候选拼音（如 ni'hao）
    var compositionDisplay: String {
        switch mode {
        case .chinese26:
            return composing
        case .chinese9:
            if let first = candidates.first, !first.pinyin.isEmpty { return first.pinyin }
            return composing
        default:
            return ""
        }
    }

    // MARK: - Mode

    func setMode(_ newMode: IMEInputMode) {
        if newMode == .chinese9 || newMode == .chinese26 { lastLettersMode = newMode }
        mode = newMode
        capsLocked = false
        clearComposition()
    }

    func toggleLanguage() {
        if isChinese {
            setMode(.english)
        } else if mode == .english {
            setMode(lastLettersMode)
        }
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

    func appendDigit(_ digit: String) {
        guard mode == .chinese9 else { return }
        guard let ch = digit.first, ch >= "2", ch <= "9" else { return }
        composing.append(ch)
        recompute()
    }

    func appendLetter(_ letter: String) {
        guard mode == .chinese26 else { return }
        let lower = letter.lowercased()
        guard lower.count == 1, let ch = lower.first, ch.isASCII, ch >= "a", ch <= "z" else { return }
        composing.append(ch)
        recompute()
    }

    private func recompute() {
        page = 0
        if mode == .chinese9 {
            candidates = engine.candidates(digits: composing, limit: 36)
        } else if mode == .chinese26 {
            candidates = engine.candidates(letters: composing, limit: 36)
        } else {
            candidates = []
        }
    }

    @discardableResult
    func deleteCompositionCharacter() -> Bool {
        guard hasComposition, !composing.isEmpty else { return false }
        composing.removeLast()
        if composing.isEmpty {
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
        recompute()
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
