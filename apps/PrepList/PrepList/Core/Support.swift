import Foundation

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }

    func adding(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self) ?? self
    }

    func days(since other: Date) -> Int {
        let a = startOfDay
        let b = other.startOfDay
        return Calendar.current.dateComponents([.day], from: b, to: a).day ?? 0
    }
}

enum Fmt {
    static let monthDay: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    static let fullDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()

    static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    static func relative(_ date: Date) -> String {
        let today = Date().startOfDay
        let day = date.startOfDay
        let delta = day.days(since: today)
        if delta == 0 { return "今天" }
        if delta == 1 { return "明天" }
        if delta == -1 { return "昨天" }
        if delta > 0 && delta <= 7 { return "\(delta) 天后" }
        if delta < 0 && delta >= -7 { return "\(-delta) 天前" }
        return monthDay.string(from: date)
    }

    /// 物资在时间轴上的标签
    static func offsetLabel(side: Side, offset: Int) -> String {
        switch side {
        case .mom:
            if offset < 0 {
                let weeks = 40 + Int(floor(Double(offset) / 7.0))
                return "孕 \(max(1, weeks)) 周"
            }
            if offset <= 3 { return "预产期前后" }
            if offset <= 10 { return "产后第 1 周" }
            return "产后第 \(offset / 7 + 1) 周"
        case .baby:
            if offset < 0 { return "出生前" }
            if offset == 0 { return "出生" }
            if offset <= 30 { return "第 1 个月" }
            return "第 \(offset / 30 + 1) 个月"
        }
    }

    static func weight(_ grams: Double) -> String {
        if grams >= 1000 { return String(format: "%.1f kg", grams / 1000) }
        return "\(Int(grams)) g"
    }
}

/// 孕周 / 月龄
enum Age {
    struct MomStatus {
        var week: Int
        var day: Int
        var daysToDue: Int
        var overdue: Bool
        var hasDue: Bool
    }

    static func mom(due: Date?, now: Date = Date()) -> MomStatus {
        guard let due else {
            return MomStatus(week: 0, day: 0, daysToDue: 0, overdue: false, hasDue: false)
        }
        let toDue = due.startOfDay.days(since: now)
        if toDue >= 0 {
            let pregnant = 280 - toDue
            return MomStatus(week: max(0, pregnant / 7), day: max(0, pregnant % 7),
                             daysToDue: toDue, overdue: false, hasDue: true)
        } else {
            return MomStatus(week: 40 + (-toDue) / 7, day: 0,
                             daysToDue: toDue, overdue: true, hasDue: true)
        }
    }

    struct BabyStatus {
        var months: Int
        var days: Int
        var totalDays: Int
        var daysToYear: Int
        var hasBirth: Bool
    }

    static func baby(birth: Date?, now: Date = Date()) -> BabyStatus {
        guard let birth else {
            return BabyStatus(months: 0, days: 0, totalDays: 0, daysToYear: 365, hasBirth: false)
        }
        let cal = Calendar.current
        let comps = cal.dateComponents([.month, .day], from: birth.startOfDay, to: now.startOfDay)
        let months = max(0, comps.month ?? 0)
        let days = max(0, comps.day ?? 0)
        let total = max(0, now.startOfDay.days(since: birth))
        return BabyStatus(months: months, days: days, totalDays: total,
                          daysToYear: max(0, 365 - total), hasBirth: true)
    }
}
