import Foundation
import SwiftUI

/// 全局状态：数据加载、收藏、免责确认。
@MainActor
final class AppModel: ObservableObject {
    enum Phase {
        case launching
        case ready
        case failed(String)
    }

    @Published private(set) var phase: Phase = .launching
    @Published private(set) var data: PulseData?
    @Published private(set) var favorites: Set<String> = []
    @Published var showDisclaimer = false

    private let favoritesKey = "maixiang.favorites.v1"
    private let disclaimerKey = "maixiang.disclaimer.v1"

    var engine: SearchEngine? {
        data.map(SearchEngine.init)
    }

    var disclaimerText: String {
        data?.meta.disclaimer ?? "本应用仅作中医脉学知识科普，不构成诊断或处方建议。"
    }

    func bootstrap() async {
        do {
            data = try Self.loadData()
            favorites = Set(UserDefaults.standard.stringArray(forKey: favoritesKey) ?? [])
            showDisclaimer = !UserDefaults.standard.bool(forKey: disclaimerKey)
            phase = .ready
        } catch {
            phase = .failed("脉象数据加载失败：\(error.localizedDescription)")
        }
    }

    func acceptDisclaimer() {
        UserDefaults.standard.set(true, forKey: disclaimerKey)
        showDisclaimer = false
    }

    func isFavorite(_ pulse: Pulse) -> Bool {
        favorites.contains(pulse.id)
    }

    func toggleFavorite(_ pulse: Pulse) {
        if favorites.contains(pulse.id) {
            favorites.remove(pulse.id)
        } else {
            favorites.insert(pulse.id)
        }
        UserDefaults.standard.set(Array(favorites.prefix(200)), forKey: favoritesKey)
    }

    private static func loadData() throws -> PulseData {
        guard let url = Bundle.main.url(forResource: "pulses", withExtension: "json") else {
            throw LoadError.missingFile
        }
        let raw = try Data(contentsOf: url)
        return try JSONDecoder().decode(PulseData.self, from: raw)
    }

    enum LoadError: LocalizedError {
        case missingFile

        var errorDescription: String? {
            switch self {
            case .missingFile: return "资源 pulses.json 未打包进 App"
            }
        }
    }
}
