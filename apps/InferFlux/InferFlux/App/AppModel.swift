import Foundation
import SwiftUI

/// 全局状态：只放跨页面共享的东西（收藏、最近访问）。
/// 计算器参数各自用 @AppStorage 持久化，不经过这里。
@MainActor
final class AppModel: ObservableObject {
    enum Phase {
        case launching
        case ready
    }

    @Published private(set) var phase: Phase = .launching
    @Published var toast: String?

    /// 收藏的页面 id
    @Published private(set) var favorites: Set<String> = []
    /// 最近打开，最新在前
    @Published private(set) var recents: [String] = []

    private let favKey = "inferflux.favorites"
    private let recKey = "inferflux.recents"

    func bootstrap() async {
        favorites = Set(UserDefaults.standard.stringArray(forKey: favKey) ?? [])
        recents = UserDefaults.standard.stringArray(forKey: recKey) ?? []
        phase = .ready
    }

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) {
            favorites.remove(id)
        } else {
            favorites.insert(id)
        }
        UserDefaults.standard.set(Array(favorites), forKey: favKey)
    }

    func markOpened(_ id: String) {
        var list = recents.filter { $0 != id }
        list.insert(id, at: 0)
        if list.count > 6 { list = Array(list.prefix(6)) }
        recents = list
        UserDefaults.standard.set(list, forKey: recKey)
    }

    func show(_ message: String) {
        toast = message
    }
}
