import Foundation

/// 主 App 工作台生成后写进 App Group，键盘扩展读取展示。
///
/// 背景：TrollStore 伪签名环境下，系统不会把「允许完全访问」授权给键盘扩展，
/// 扩展进程运行在受限沙盒里（不能联网、不能写剪贴板、共享容器只读）。
/// 唯一可靠的通道是：主 App 写共享容器 → 键盘只读。
struct SharedResultPayload: Codable, Equatable {
    var timestamp: Double
    var tab: String
    var input: String
    var items: [String]
    /// v2：帮我回的洞察（旧数据没有此字段，解码为 nil）
    var insight: AnalysisInsight? = nil

    var tabTitle: String {
        KeyboardTab(rawValue: tab)?.title ?? tab
    }
}

enum SharedResults {
    static let key = "jianpan.shared.results.v1"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: ConfigStore.appGroupID) ?? .standard
    }

    static func save(tab: KeyboardTab, input: String, items: [String], insight: AnalysisInsight? = nil) {
        let payload = SharedResultPayload(
            timestamp: Date().timeIntervalSince1970,
            tab: tab.rawValue,
            input: input,
            items: items,
            insight: insight
        )
        if let data = try? JSONEncoder().encode(payload) {
            let d = defaults
            d.set(data, forKey: key)
            d.synchronize()
        }
    }

    static func load() -> SharedResultPayload? {
        guard let data = defaults.data(forKey: key),
              let payload = try? JSONDecoder().decode(SharedResultPayload.self, from: data),
              !payload.items.isEmpty else {
            return nil
        }
        return payload
    }

    static func clear() {
        defaults.removeObject(forKey: key)
    }
}
