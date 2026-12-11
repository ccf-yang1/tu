import Foundation

// MARK: - 顶层

struct RootData: Codable {
    let version: String
    let app: String
    let crop: Double
    let safeShutter: [String: String]
    let groups: [SceneGroup]
    let scenes: [TravelScene]
    let lenses: [LensItem]
    let basics: [Article]
    let meta: Meta

    enum CodingKeys: String, CodingKey {
        case version, app, crop, groups, scenes, lenses, basics, meta
        case safeShutter = "safe_shutter"
    }

    struct Meta: Codable {
        let sceneCats: [String]
        let basicCats: [String]
        enum CodingKeys: String, CodingKey {
            case sceneCats = "scene_cats"
            case basicCats = "basic_cats"
        }
    }
}

// MARK: - 场景

struct SceneGroup: Codable, Identifiable {
    let id: String
    let name: String
    let desc: String
}

struct TravelScene: Codable, Identifiable {
    let id: String
    let name: String
    let group: String
    let icon: String
    let condition: String
    let lens: String
    let aperture: String
    let shutter: String
    let iso: String
    let pnote: String
    let focus: String
    let pose: String
    let tips: [String]
    let pitfalls: [String]
    let tags: [String]
}

// MARK: - 镜头

struct LensItem: Codable, Identifiable {
    let id: String
    let name: String
    let nick: String
    let equiv: String
    let specs: [String: String]
    let use: [String]
    let cards: [String]
}

// MARK: - 基础知识

struct Article: Codable, Identifiable {
    let id: String
    let cat: String
    let title: String
    let icon: String
    let body: [String]
    let kw: [String]
    /// 对照表（场景/参数/说明），可选
    let table: [ArticleRow]?
    /// 分组条目（什么时候用/注意什么），可选
    let groups: [ArticleGroup]?
}

struct ArticleRow: Codable, Identifiable {
    let k: String
    let v: String
    let n: String?
    var id: String { k + v }
}

struct ArticleGroup: Codable, Identifiable {
    let title: String
    let items: [String]
    var id: String { title }
}
