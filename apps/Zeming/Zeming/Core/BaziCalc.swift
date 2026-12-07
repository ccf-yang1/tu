import Foundation

/// 本机排盘：给「点击这一刻」用。
///
/// 预产期那 44 天（2027-02-15 ~ 03-30）直接用打包好的 6,336 条排盘；
/// 之外的时刻用这里现算——四柱按万年历规则（日柱用儒略日、月柱查节气表），
/// 真太阳时用近似公式（与原始网页的偏移差 1 分钟内），强弱与宜补只看明面五行个数。
/// 结果会在面板上标明「本机推算」。
enum BaziCalc {
    static let stemChars: [Character] = Array("甲乙丙丁戊己庚辛壬癸")
    static let branchChars: [Character] = Array("子丑寅卯辰巳午未申酉戌亥")
    static let order = ["金", "木", "水", "火", "土"]
    /// 与预置数据一致的显示顺序：木 火 土 金 水
    static let countOrder = ["木", "火", "土", "金", "水"]

    static let stemEl: [Character: String] = [
        "甲": "木", "乙": "木", "丙": "火", "丁": "火", "戊": "土",
        "己": "土", "庚": "金", "辛": "金", "壬": "水", "癸": "水"
    ]
    static let branchEl: [Character: String] = [
        "子": "水", "丑": "土", "寅": "木", "卯": "木", "辰": "土", "巳": "火",
        "午": "火", "未": "土", "申": "金", "酉": "金", "戌": "土", "亥": "水"
    ]
    /// 生我者（印）
    static let generator: [String: String] = ["木": "水", "火": "木", "土": "火", "金": "土", "水": "金"]
    /// 克我者（官杀）
    static let controller: [String: String] = ["木": "金", "火": "水", "土": "木", "金": "火", "水": "土"]
    /// 我生者（食伤）
    static let child: [String: String] = ["木": "火", "火": "土", "土": "金", "金": "水", "水": "木"]
    /// 我克者（财）
    static let wealth: [String: String] = ["木": "土", "火": "金", "土": "水", "金": "木", "水": "火"]

    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return c
    }()

    /// 节气表覆盖 2019–2036；超出这个范围月柱会失准，选时间时直接限制住
    static let supportedStart = cal.date(from: DateComponents(year: 2019, month: 1, day: 1)) ?? Date()
    static let supportedEnd = cal.date(from: DateComponents(year: 2036, month: 12, day: 31, hour: 23, minute: 59)) ?? Date()

    static func clampToSupported(_ date: Date) -> Date {
        min(max(date, supportedStart), supportedEnd)
    }

    private struct Term {
        let date: Date
        /// 月支序号：0 子、1 丑、2 寅 …
        let branch: Int
    }

    static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    private static let terms: [Term] = {
        guard let url = Bundle.main.url(forResource: "terms", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([[String]].self, from: data) else {
            return []
        }
        return raw.compactMap { pair in
            guard pair.count == 2,
                  let date = stamp.date(from: pair[0]),
                  let branch = Int(pair[1]) else { return nil }
            return Term(date: date, branch: branch)
        }
    }()

    // MARK: 对外

    /// 这一刻的排盘（本机推算）
    static func row(at date: Date) -> BaziRow {
        let bj = cal.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: date)
        let year = bj.year ?? 2000
        let month = bj.month ?? 1
        let day = bj.day ?? 1

        let offset = trueOffsetMinutes(date)
        let trueDate = date.addingTimeInterval(TimeInterval(offset * 60))
        let tc = cal.dateComponents([.year, .month, .day, .hour, .minute], from: trueDate)
        let tHour = tc.hour ?? 0
        let tMinute = tc.minute ?? 0

        // 日柱：晚子时（真太阳时 23 点后）算次日
        var dy = tc.year ?? year
        var dm = tc.month ?? month
        var dd = tc.day ?? day
        if tHour == 23, let next = cal.date(byAdding: .day, value: 1, to: trueDate) {
            let n = cal.dateComponents([.year, .month, .day], from: next)
            dy = n.year ?? dy; dm = n.month ?? dm; dd = n.day ?? dd
        }
        let jdn = julianDay(y: dy, m: dm, d: dd)
        let dayIndex = ((jdn + 49) % 60 + 60) % 60
        let dayStem = dayIndex % 10

        // 年柱：以立春为界
        let liChun = termDate(year: tc.year ?? year, branch: 2) ?? makeDate(year: year, month: 2, day: 4)
        let solarYear = trueDate < liChun ? (tc.year ?? year) - 1 : (tc.year ?? year)
        let yearIndex = ((solarYear - 4) % 60 + 60) % 60
        let yearStem = yearIndex % 10

        // 月柱：查节气表 + 五虎遁
        let mBranch = monthBranch(for: trueDate)
        let monthOrder = (mBranch - 2 + 12) % 12
        let monthStem = ((yearStem % 5) * 2 + 2 + monthOrder) % 10

        // 时柱：五鼠遁
        let hourBranch = ((tHour + 1) / 2) % 12
        let hourStem = ((dayStem % 5) * 2 + hourBranch) % 10

        let pillars = [
            pillar(stem: yearStem, branch: yearIndex),
            pillar(stem: monthStem, branch: mBranch),
            pillar(stem: dayStem, branch: dayIndex),
            pillar(stem: hourStem, branch: hourBranch)
        ]

        // 五行个数（八个字逐个算）
        var counts: [String: Int] = [:]
        for e in order { counts[e] = 0 }
        for (i, ch) in pillars.joined().enumerated() {
            let el = i % 2 == 0 ? stemEl[ch] : branchEl[ch]
            if let el { counts[el, default: 0] += 1 }
        }
        let total = counts.values.reduce(0, +)
        let cntText = countOrder.map { "\($0)\(counts[$0] ?? 0)" }.joined(separator: " ")

        let dmEl = stemEl[stemChars[dayStem]] ?? "土"
        let same = (counts[dmEl] ?? 0) + (counts[generator[dmEl] ?? ""] ?? 0)
        let ratio = total == 0 ? 0 : Double(same) / Double(total)
        let strength = ratio >= 0.625 ? "偏强" : (ratio <= 0.375 ? "偏弱" : "中和")

        // 宜补：偏弱补印比，偏强补官食财，中和挑最少的
        var candidates: [String]
        switch strength {
        case "偏弱":
            candidates = [generator[dmEl] ?? dmEl, dmEl]
        case "偏强":
            candidates = [controller[dmEl] ?? dmEl, child[dmEl] ?? dmEl, wealth[dmEl] ?? dmEl]
        default:
            candidates = order
        }
        candidates.sort { (counts[$0] ?? 0) < (counts[$1] ?? 0) }
        let picks = Array(candidates.prefix(2))
        let direction = picks.joined()
        let favor = picks.joined(separator: "、")
        let note = picks.count == 2 ? "补\(picks[0])为主、补\(picks[1])为辅" : "补\(picks[0])"
        let weakest = order.min { (counts[$0] ?? 0) < (counts[$1] ?? 0) } ?? "金"
        let maxCount = counts.values.max() ?? 0
        let dominant = order.filter { (counts[$0] ?? 0) == maxCount && maxCount > 0 }.joined(separator: "、")

        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let dateText = String(format: "%04d-%02d-%02d", year, month, day)
        let timeText = String(format: "%02d:%02d", bj.hour ?? 0, bj.minute ?? 0)

        return BaziRow(
            date: dateText,
            week: weekdays[max(0, min(6, (bj.weekday ?? 1) - 1))],
            time: timeText,
            slot: timeText,
            trueTime: stamp.string(from: trueDate),
            shichen: String(branchChars[hourBranch]) + "时",
            bazi: pillars.joined(separator: " "),
            dayMaster: String(stemChars[dayStem]) + dmEl,
            strength: strength,
            counts: cntText,
            dominant: dominant,
            weakElement: weakest,
            favor: favor,
            direction: direction,
            directionNote: note,
            note: "此刻不在预产期数据表内，四柱由本机按万年历推算；真太阳时为近似值，强弱与宜补只看明面五行"
        )
    }

    /// 真太阳时相对北京时间的偏移（分钟）
    static func trueOffsetMinutes(_ date: Date) -> Int {
        let day = cal.ordinality(of: .day, in: .year, for: date) ?? 1
        let b = 2 * Double.pi * Double(day - 81) / 365.0
        let eot = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)
        // +6 分钟与原始网页的偏移曲线对齐（约 121.5°E）
        return Int((eot + 6).rounded())
    }

    // MARK: 内部

    private static func pillar(stem: Int, branch: Int) -> String {
        String(stemChars[(stem % 10 + 10) % 10]) + String(branchChars[(branch % 12 + 12) % 12])
    }

    private static func julianDay(y: Int, m: Int, d: Int) -> Int {
        let a = (14 - m) / 12
        let yy = y + 4800 - a
        let mm = m + 12 * a - 3
        return d + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400 - 32045
    }

    private static func monthBranch(for date: Date) -> Int {
        guard !terms.isEmpty else { return 2 }
        var idx = 0
        for (i, t) in terms.enumerated() where t.date <= date { idx = i }
        return terms[idx].branch
    }

    private static func termDate(year: Int, branch: Int) -> Date? {
        terms.first { cal.component(.year, from: $0.date) == year && $0.branch == branch }?.date
    }

    private static func makeDate(year: Int, month: Int, day: Int) -> Date {
        cal.date(from: DateComponents(year: year, month: month, day: day, hour: 10)) ?? Date()
    }

    // MARK: 自检（截图 CI 会跑，结果在 app-log.txt 里）

    static func selfTest() {
        let cases: [(String, String, String)] = [
            ("2027-03-01 10:00", "丁未 壬寅 己卯 己巳", "巳时"),
            ("2027-02-15 00:00", "丁未 壬寅 乙丑 丙子", "子时"),
            ("2027-02-15 07:50", "丁未 壬寅 乙丑 庚辰", "辰时"),
            ("2027-03-05 10:00", "丁未 壬寅 癸未 丁巳", "巳时"),
            ("2027-03-06 10:00", "丁未 癸卯 甲申 己巳", "巳时"),
            ("2027-03-25 12:00", "丁未 癸卯 癸卯 戊午", "午时")
        ]
        var pass = 0
        for (text, expected, sc) in cases {
            guard let d = stamp.date(from: text) else { continue }
            let r = row(at: d)
            let ok = r.bazi == expected && r.shichen == sc
            if ok { pass += 1 }
            NSLog("[bazi] %@ -> %@ %@ %@ %@ %@ %@", text, r.bazi, r.shichen, r.counts, r.strength, r.direction, ok ? "OK" : "期望 \(expected) \(sc)")
        }
        NSLog("[bazi] selfTest %d/%d", pass, cases.count)
    }
}
