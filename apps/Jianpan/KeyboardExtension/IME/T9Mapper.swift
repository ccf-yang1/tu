import Foundation

/// 九宫格数字 ↔ 拼音字母映射（2→ABC … 9→WXYZ）
enum T9Mapper {
    static let digitToLetters: [Character: [Character]] = [
        "2": ["a", "b", "c"],
        "3": ["d", "e", "f"],
        "4": ["g", "h", "i"],
        "5": ["j", "k", "l"],
        "6": ["m", "n", "o"],
        "7": ["p", "q", "r", "s"],
        "8": ["t", "u", "v"],
        "9": ["w", "x", "y", "z"]
    ]

    static let letterToDigit: [Character: Character] = {
        var map: [Character: Character] = [:]
        for (digit, letters) in digitToLetters {
            for letter in letters { map[letter] = digit }
        }
        return map
    }()

    /// "nihao" → "64426"
    static func digits(for letters: String) -> String {
        var out = ""
        out.reserveCapacity(letters.count)
        for ch in letters.lowercased() {
            if let d = letterToDigit[ch] { out.append(d) }
        }
        return out
    }

    static func letter(for digit: Character, index: Int) -> Character? {
        guard let letters = digitToLetters[digit], !letters.isEmpty else { return nil }
        return letters[((index % letters.count) + letters.count) % letters.count]
    }
}
