import Foundation

// MARK: - 名字

struct NameEntry: Codable, Identifiable, Hashable {
    let id: String
    /// 双字名，不含姓
    let name: String
    let py: String
    let sex: String
    let main: String
    let els: [String]
    /// 出处大类：诗经 / 楚辞 / 诗词 / 诸子 / 典籍 / 成语 / 山川 / 四时 / 祝愿
    let cat: String
    let src: String
    let quote: String
    let mean: String
    let short: String
    /// 气质：清雅 / 温润 / 疏朗 / 大气 / 灵动 / 书卷 / 英气 / 质朴
    let style: String
    /// 常见度：0 常见，1 适中，2 少见
    let rare: Int

    /// 加上姓氏的全名
    func full(_ surname: String) -> String {
        surname + name
    }

    /// 去重后的五行（金金 → 金）
    var elementLabel: String {
        var out: [String] = []
        for e in els where !out.contains(e) { out.append(e) }
        return out.joined()
    }

    var rarityText: String {
        switch rare {
        case 0: return "常见"
        case 2: return "少见"
        default: return "适中"
        }
    }

    /// 这一盘宜补里，这个名占了几个字
    func hitCount(_ wanted: Set<String>) -> Int {
        els.filter { wanted.contains($0) }.count
    }
}

// MARK: - 排盘

struct BaziRow: Codable, Identifiable, Hashable {
    let date: String
    let week: String
    let time: String
    let slot: String
    let trueTime: String
    let shichen: String
    let bazi: String
    let dayMaster: String
    let strength: String
    let counts: String
    let dominant: String
    let weakElement: String
    let favor: String
    let direction: String
    let directionNote: String
    let note: String

    enum CodingKeys: String, CodingKey {
        case date = "d", week = "w", time = "bj", slot = "s", trueTime = "t"
        case shichen = "sc", bazi = "bz", dayMaster = "dm", strength = "st"
        case counts = "cnt", dominant = "dom", weakElement = "wk", favor = "fav"
        case direction = "g", directionNote = "gd", note = "n"
    }

    var id: String { date + "|" + time }

    /// "丁未 壬寅 乙丑 丙子" → 四柱
    var pillars: [String] {
        bazi.split(separator: " ").map(String.init)
    }

    /// 这一盘宜补的五行集合
    var wanted: Set<String> {
        ZemLogic.elements(of: direction)
    }

    /// 这一盘的主补五行
    var primaryWanted: String? {
        ZemLogic.primaryElement(of: direction)
    }

    /// 五行个数，固定按 金木水火土 排序
    var fiveCounts: [(element: String, count: Int)] {
        ZemLogic.parseCounts(counts)
    }

    var dayText: String {
        // 2027-03-01 → 3 月 1 日
        let parts = date.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) else { return date }
        return "\(m) 月 \(d) 日"
    }
}

// MARK: - 整包

struct ZemData: Codable {
    let version: String
    let rows: [BaziRow]
    let names: [NameEntry]
}

// MARK: - 纯逻辑（可单独 typecheck）

enum ZemLogic {
    static let elementsOrder = ["金", "木", "水", "火", "土"]
    static let catOptions = ["诗经", "楚辞", "诗词", "诸子", "典籍", "成语", "山川", "四时", "祝愿"]
    static let styleOptions = ["清雅", "温润", "疏朗", "大气", "灵动", "书卷", "英气", "质朴"]

    /// 主补方向：取第一个五行字；风格词映射到最接近的五行
    static func primaryElement(of direction: String) -> String? {
        for ch in direction {
            let s = String(ch)
            if elementsOrder.contains(s) { return s }
        }
        if direction.contains("温暖") { return "火" }
        if direction.contains("文雅") { return "木" }
        return nil
    }

    /// 把「金水」「土金」「温暖」「文雅」这类方向转成五行集合
    static func elements(of direction: String) -> Set<String> {
        var out = Set<String>()
        for ch in direction {
            let s = String(ch)
            if elementsOrder.contains(s) { out.insert(s) }
        }
        if direction.contains("温暖") { out.formUnion(["火", "木"]) }
        if direction.contains("文雅") { out.formUnion(["木", "水"]) }
        return out
    }

    /// "木2 火2 土2 金0 水2" → [(金,0),(木,2),(水,2),(火,2),(土,2)]
    static func parseCounts(_ text: String) -> [(element: String, count: Int)] {
        var dict: [String: Int] = [:]
        let parts = text.split(separator: " ")
        for p in parts {
            guard let last = p.last, last.isNumber else { continue }
            let el = String(p.dropLast())
            dict[el] = Int(String(last)) ?? 0
        }
        return elementsOrder.map { ($0, dict[$0] ?? 0) }
    }

    /// 天干五行
    static func stemElement(_ stem: String) -> String {
        switch stem {
        case "甲", "乙": return "木"
        case "丙", "丁": return "火"
        case "戊", "己": return "土"
        case "庚", "辛": return "金"
        case "壬", "癸": return "水"
        default: return "土"
        }
    }

    /// 地支五行
    static func branchElement(_ branch: String) -> String {
        switch branch {
        case "寅", "卯": return "木"
        case "巳", "午": return "火"
        case "申", "酉": return "金"
        case "亥", "子": return "水"
        default: return "土"
        }
    }

    /// 一柱（"丁未"）里天干/地支的五行
    static func pillarElements(_ pillar: String) -> [String] {
        guard pillar.count >= 2 else { return [] }
        let chars = Array(pillar)
        return [stemElement(String(chars[0])), branchElement(String(chars[1]))]
    }

    /// 候选：先按命中字数，再按名字库顺序
    static func rank(_ names: [NameEntry], wanted: Set<String>) -> [NameEntry] {
        names
            .map { ($0, $0.hitCount(wanted)) }
            .filter { $0.1 > 0 }
            .enumerated()
            .sorted { a, b in
                if a.element.1 != b.element.1 { return a.element.1 > b.element.1 }
                return a.offset < b.offset
            }
            .map { $0.element.0 }
    }

    /// 一天里的 10 分钟格，按 00:00 起
    static func slots(of date: String, rows: [BaziRow]) -> [BaziRow] {
        rows.filter { $0.date == date }.sorted { $0.time < $1.time }
    }
}
