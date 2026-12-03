import Foundation

// MARK: - 基础类型

enum Side: String, Codable, CaseIterable, Identifiable {
    case mom
    case baby

    var id: String { rawValue }
    var title: String { self == .mom ? "妈妈" : "宝宝" }
    var tabTitle: String { self == .mom ? "妈妈清单" : "宝宝清单" }
    var accentHex: Int { self == .mom ? 0xD9663D : 0x4F8F6B }
}

enum ItemKind: String, Codable {
    case supply   // 物资：有数量、可标记已买、计入进度
    case tip      // 注意事项：纯文本，不占购买清单
}

struct Category: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var icon: String
    var tintHex: Int
    var side: Side
    var order: Int
    var isCustom: Bool

    init(id: String, name: String, icon: String, tintHex: Int,
         side: Side, order: Int, isCustom: Bool = false) {
        self.id = id
        self.name = name
        self.icon = icon
        self.tintHex = tintHex
        self.side = side
        self.order = order
        self.isCustom = isCustom
    }
}

struct Item: Identifiable, Codable, Hashable {
    var id: String
    var side: Side
    var kind: ItemKind
    var title: String
    var note: String
    var categoryID: String
    /// 相对基准日的天数：妈妈以预产期为 0，宝宝以出生日为 0
    var offsetDays: Int
    var quantity: Double
    var unit: String
    var isBought: Bool
    var boughtAt: Date?
    var createdAt: Date
    var updatedAt: Date

    init(id: String = UUID().uuidString,
         side: Side,
         kind: ItemKind = .supply,
         title: String,
         note: String = "",
         categoryID: String,
         offsetDays: Int,
         quantity: Double = 1,
         unit: String = "个",
         isBought: Bool = false,
         boughtAt: Date? = nil,
         createdAt: Date = Date(),
         updatedAt: Date = Date()) {
        self.id = id
        self.side = side
        self.kind = kind
        self.title = title
        self.note = note
        self.categoryID = categoryID
        self.offsetDays = offsetDays
        self.quantity = quantity
        self.unit = unit
        self.isBought = isBought
        self.boughtAt = boughtAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var quantityText: String {
        if quantity <= 0 { return "" }
        let rounded = quantity.rounded()
        if abs(quantity - rounded) < 0.01 {
            return "\(Int(rounded)) \(unit)"
        }
        return String(format: "%.1f %@", quantity, unit)
    }
}

// MARK: - 文档

struct Doc: Codable {
    var version: Int
    var dueDate: Date?
    var birthDate: Date?
    var categories: [Category]
    var items: [Item]
    var updatedAt: Date
    var lastBackupAt: Date?
    var hideBoughtByDefault: Bool
    var showTips: Bool

    init(version: Int = 1,
         dueDate: Date? = nil,
         birthDate: Date? = nil,
         categories: [Category] = [],
         items: [Item] = [],
         updatedAt: Date = Date(),
         lastBackupAt: Date? = nil,
         hideBoughtByDefault: Bool = false,
         showTips: Bool = true) {
        self.version = version
        self.dueDate = dueDate
        self.birthDate = birthDate
        self.categories = categories
        self.items = items
        self.updatedAt = updatedAt
        self.lastBackupAt = lastBackupAt
        self.hideBoughtByDefault = hideBoughtByDefault
        self.showTips = showTips
    }

    // 容错解码：以后加字段不会把老数据整份丢掉
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        dueDate = try? c.decodeIfPresent(Date.self, forKey: .dueDate)
        birthDate = try? c.decodeIfPresent(Date.self, forKey: .birthDate)
        categories = (try? c.decode([Category].self, forKey: .categories)) ?? []
        items = (try? c.decode([Item].self, forKey: .items)) ?? []
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
        lastBackupAt = try? c.decodeIfPresent(Date.self, forKey: .lastBackupAt)
        hideBoughtByDefault = (try? c.decode(Bool.self, forKey: .hideBoughtByDefault)) ?? false
        showTips = (try? c.decode(Bool.self, forKey: .showTips)) ?? true
    }

    // MARK: 查询

    func category(_ id: String) -> Category? {
        categories.first { $0.id == id }
    }

    func categories(of side: Side) -> [Category] {
        categories.filter { $0.side == side }.sorted { $0.order < $1.order }
    }

    func items(of side: Side) -> [Item] {
        items.filter { $0.side == side }
    }

    /// 未买物资数（不含注意事项）
    func pendingCount(of side: Side) -> Int {
        items.filter { $0.side == side && $0.kind == .supply && !$0.isBought }.count
    }

    func supplyCount(of side: Side) -> Int {
        items.filter { $0.side == side && $0.kind == .supply }.count
    }

    func boughtCount(of side: Side) -> Int {
        items.filter { $0.side == side && $0.kind == .supply && $0.isBought }.count
    }

    /// 妈妈：预产期；宝宝：出生日（未填则退回预产期）
    func referenceDate(for side: Side) -> Date {
        switch side {
        case .mom:
            return dueDate ?? Date()
        case .baby:
            return birthDate ?? dueDate ?? Date()
        }
    }

    func date(for item: Item) -> Date {
        referenceDate(for: item.side).adding(days: item.offsetDays)
    }
}

// MARK: - 时间分段

struct Bucket: Identifiable, Hashable {
    let id: String
    let title: String
    let hint: String
    let range: ClosedRange<Int>
}

enum Timeline {
    static let mom: [Bucket] = [
        Bucket(id: "m0", title: "孕 34–36 周", hint: "提前备好，别等发动", range: -70 ... -21),
        Bucket(id: "m1", title: "孕 37–39 周", hint: "随时可能生，待产包放门口", range: -20 ... -7),
        Bucket(id: "m2", title: "待产住院", hint: "进产房和住院这几天", range: -6 ... 3),
        Bucket(id: "m3", title: "产后第 1 周", hint: "排恶露、开奶、清淡饮食", range: 4 ... 10),
        Bucket(id: "m4", title: "产后第 2–4 周", hint: "逐步进补，别急着大补", range: 11 ... 30),
        Bucket(id: "m5", title: "产后 2–3 个月", hint: "恢复体力与体型", range: 31 ... 120)
    ]

    static let baby: [Bucket] = [
        Bucket(id: "b0", title: "出生前备好", hint: "出院就要用，提前洗晒", range: -60 ... -1),
        Bucket(id: "b1", title: "0–1 个月", hint: "吃睡拉三件事", range: 0 ... 30),
        Bucket(id: "b2", title: "1–3 个月", hint: "抬头、追视、作息渐稳", range: 31 ... 90),
        Bucket(id: "b3", title: "3–6 个月", hint: "翻身、出牙、准备辅食", range: 91 ... 180),
        Bucket(id: "b4", title: "6–9 个月", hint: "坐、爬、加辅食", range: 181 ... 270),
        Bucket(id: "b5", title: "9–12 个月", hint: "扶站、学步、断夜奶", range: 271 ... 420)
    ]

    static func all(_ side: Side) -> [Bucket] {
        side == .mom ? mom : baby
    }

    static func bucket(for side: Side, offset: Int) -> Bucket {
        let list = all(side)
        if let hit = list.first(where: { $0.range.contains(offset) }) { return hit }
        if offset < (list.first?.range.lowerBound ?? 0) {
            return Bucket(id: "early", title: "更早", hint: "提前很久准备", range: -9999 ... -9999)
        }
        return Bucket(id: "late", title: "更晚", hint: "超出清单范围", range: 9999 ... 9999)
    }
}
