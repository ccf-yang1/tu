import Foundation

@MainActor
final class Store: ObservableObject {
    @Published private(set) var data: RootData
    @Published private(set) var favorites: Set<String>
    @Published private(set) var checklist: [String: Bool]

    private let favKey = "r50.favorites"
    private let ckKey = "r50.checklist"

    static let checklistItems: [(id: String, title: String, note: String)] = [
        ("battery",  "电池 ≥ 50%",            "提示续航约 410 张，拍一天带备用电"),
        ("storage",  "存储卡剩余空间",        "RAW 很吃卡，一天 32G 起"),
        ("datetime", "日期时间正确",          "错了照片排序和回忆都对不上"),
        ("format",   "格式选 RAW+JPG / RAW",  "要后期就 RAW；只发朋友圈 JPG 也够"),
        ("lens",     "镜头擦拭 + 遮光罩",     "逆光场景没罩子会一片白雾"),
        ("grid",     "网格线 + 水平仪开启",   "构图横平竖直"),
        ("afmode",   "对焦模式对准题材",      "拍娃宠物切 SERVO + 被摄体识别"),
        ("test",     "拍一张试片看直方图",    "别只看屏幕，屏幕会骗人"),
    ]

    init() {
        guard let url = Bundle.main.url(forResource: "scenes", withExtension: "json") else {
            data = RootData(version: "0", app: "", crop: 1.6, safeShutter: [:], groups: [], scenes: [], lenses: [], basics: [],
                            meta: .init(sceneCats: [], basicCats: []))
            favorites = []; checklist = [:]
            return
        }
        do {
            data = try JSONDecoder().decode(RootData.self, from: Data(contentsOf: url))
        } catch {
            fatalError("scenes.json 解码失败: \(error)")
        }
        let d = UserDefaults.standard
        favorites = Set(d.stringArray(forKey: favKey) ?? [])
        checklist = (d.dictionary(forKey: ckKey) as? [String: Bool]) ?? [:]
    }

    // MARK: 收藏

    func isFav(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
        UserDefaults.standard.set(Array(favorites), forKey: favKey)
    }

    // MARK: 清单

    func isChecked(_ id: String) -> Bool { checklist[id] ?? false }

    func toggleCheck(_ id: String) {
        checklist[id] = !isChecked(id)
        UserDefaults.standard.set(checklist, forKey: ckKey)
    }

    func doneCount() -> Int { Store.checklistItems.filter { isChecked($0.id) }.count }

    // MARK: 数据访问

    func scenes(in group: String) -> [TravelScene] {
        data.scenes.filter { $0.group == group }
    }

    func scene(id: String) -> TravelScene? {
        data.scenes.first { $0.id == id }
    }

    func articles(cat: String?) -> [Article] {
        guard let cat, !cat.isEmpty, cat != "全部" else { return data.basics }
        return data.basics.filter { $0.cat == cat }
    }

    func searchScenes(_ raw: String) -> [TravelScene] {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return data.scenes }
        return data.scenes.filter { s in
            s.name.localizedCaseInsensitiveContains(q)
                || s.condition.localizedCaseInsensitiveContains(q)
                || s.lens.localizedCaseInsensitiveContains(q)
                || s.tags.contains { $0.localizedCaseInsensitiveContains(q) }
        }
    }

    /// 按当前时段给场景建议
    func todayScene(hour: Int) -> TravelScene? {
        let id: String
        switch hour {
        case 5..<8:      id = "sunrise"
        case 8..<11:     id = "flower_field"
        case 11..<14:    id = "seashore_noon"
        case 14..<17:    id = "street"
        case 17..<19:    id = "seashore_sunset"
        case 19..<21:    id = "seashore_bluehour"
        default:         id = "night_portrait"
        }
        return scene(id: id)
    }

    func todayHint(hour: Int) -> String {
        switch hour {
        case 5..<8:   return "日出前后光最戏剧，抓紧黄金一小时"
        case 8..<11:  return "上午柔光拍人舒服，别等正午硬光"
        case 11..<14: return "正午顶光难拍：低头/帽子/树荫/剪影"
        case 14..<17: return "下午斜光立体感最好，扫街拍照都合适"
        case 17..<19: return "黄金时刻！逆光发丝光就趁现在"
        case 19..<21: return "蓝调时刻：天蓝灯暖，20 分钟窗口"
        default:      return "夜场靠大光圈和灯箱借光，快门 1/100 起步"
        }
    }
}
