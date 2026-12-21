import Foundation

/// 四套风景主题。颜色用 RGB 元组保存，Core 层不依赖 SwiftUI。
enum Theme: String, Codable, CaseIterable, Identifiable {
    case seaside
    case mountain
    case cityNight
    case forest

    var id: String { rawValue }

    var name: String {
        switch self {
        case .seaside: return "海滨公路"
        case .mountain: return "山间小径"
        case .cityNight: return "城市夜景"
        case .forest: return "森林秘境"
        }
    }

    /// 草地 / 背景色
    var groundRGB: (Double, Double, Double) {
        switch self {
        case .seaside: return (0.44, 0.68, 0.48)
        case .mountain: return (0.38, 0.55, 0.40)
        case .cityNight: return (0.17, 0.23, 0.33)
        case .forest: return (0.20, 0.42, 0.27)
        }
    }

    /// 路面色
    var roadRGB: (Double, Double, Double) {
        switch self {
        case .seaside: return (0.36, 0.40, 0.45)
        case .mountain: return (0.40, 0.39, 0.36)
        case .cityNight: return (0.20, 0.22, 0.28)
        case .forest: return (0.33, 0.36, 0.31)
        }
    }

    /// 树 / 植被色
    var treeRGB: (Double, Double, Double) {
        switch self {
        case .seaside: return (0.18, 0.49, 0.26)
        case .mountain: return (0.16, 0.40, 0.24)
        case .cityNight: return (0.30, 0.36, 0.46)
        case .forest: return (0.10, 0.32, 0.16)
        }
    }

    /// 商铺色
    var shopRGB: (Double, Double, Double) {
        switch self {
        case .seaside: return (0.98, 0.72, 0.42)
        case .mountain: return (0.86, 0.60, 0.42)
        case .cityNight: return (0.45, 0.38, 0.92)
        case .forest: return (0.78, 0.58, 0.38)
        }
    }

    var isNight: Bool { self == .cityNight }

    static func theme(atDistance meters: Double) -> Theme {
        let count = Theme.allCases.count
        let index = Int(max(0, meters) / 2000) % count
        return Theme.allCases[index]
    }
}

enum Steer: String {
    case none
    case left
    case right
}

struct Obstacle: Identifiable, Equatable {
    enum Kind: String, Codable {
        case tree
        case shop
        case car
    }

    let id: UUID
    var kind: Kind
    /// 横向位置，归一化 0...1
    var x: Double
    /// 纵向位置，归一化 0...1（0 屏幕顶部，1 底部）
    var y: Double
    /// 归一化宽高
    var width: Double
    var height: Double
    /// 横向速度（仅别的车）
    var vx: Double

    var label: String {
        switch kind {
        case .tree: return "撞到树了"
        case .shop: return "撞到商铺了"
        case .car: return "撞到别的车了"
        }
    }
}

/// 每次给 UI 的一帧快照，UI 只读它，不碰引擎内部状态。
struct GameSnapshot {
    var distance: Double = 0
    var speed: Double = 0
    var carX: Double = 0.5
    var carAngle: Double = 0
    var theme: Theme = .seaside
    var crashCount: Int = 0
    var obstacles: [Obstacle] = []
    /// 递增计数，UI 用 onChange 检测碰撞 / 换主题
    var crashSerial: Int = 0
    var lastCrashLabel: String = ""
    var themeSerial: Int = 0
}

/// 本地存档，明文，无敏感数据。
struct SaveRecord: Codable {
    var bestDistance: Double = 0
    var totalDistance: Double = 0
    var totalCrashes: Int = 0
    /// 上次结束时的里程，用于「继续上次」
    var lastSessionDistance: Double = 0
    var sensitivity: Double = 1.0
    var showHUD: Bool = true
    var showTouchHint: Bool = true
}

enum SaveStore {
    static let key = "joyride.save.v1"

    static func load() -> SaveRecord {
        guard let data = UserDefaults.standard.data(forKey: key),
              let record = try? JSONDecoder().decode(SaveRecord.self, from: data) else {
            return SaveRecord()
        }
        return record
    }

    static func save(_ record: SaveRecord) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
