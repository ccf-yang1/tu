import Foundation

// MARK: - 数据模型（对应 Resources/pulses.json）

struct PulseData: Codable {
    let meta: PulseMeta
    let groups: [PulseGroup]
    let pulses: [Pulse]
}

struct PulseMeta: Codable {
    let title: String
    let subtitle: String
    let version: String
    let sources: [String]
    let disclaimer: String
    let tagGroups: [TagGroup]
    let tagAliases: [String: String]
}

struct TagGroup: Codable, Identifiable {
    var id: String { name }
    let name: String
    let desc: String
    let tags: [String]
}

struct PulseGroup: Codable, Identifiable {
    let id: String
    let name: String
    let desc: String
}

struct Pulse: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let pinyin: String
    let group: String
    let order: Int
    let oneLine: String
    let feature: String
    let classic: String
    let main: String
    let tags: [String]
    let symptoms: [String]
    let patterns: [Pattern]
    let foods: [Food]
    let diff: String
    let warning: String

    static func == (lhs: Pulse, rhs: Pulse) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct Pattern: Codable, Identifiable, Hashable {
    var id: String { name }
    let name: String
    let signs: String
    let method: String
    let formula: String
    let herbs: String
    let note: String
}

struct Food: Codable, Identifiable, Hashable {
    var id: String { name + forWhat }
    let name: String
    let forWhat: String
    let items: String
    let how: String
    let avoid: String

    enum CodingKeys: String, CodingKey {
        case name
        case forWhat = "for"
        case items, how, avoid
    }
}

// MARK: - 搜索结果

struct SearchHit: Identifiable {
    let pulse: Pulse
    let score: Int
    let matchedTags: [String]
    let matchedSymptoms: [String]

    var id: String { pulse.id }
}
