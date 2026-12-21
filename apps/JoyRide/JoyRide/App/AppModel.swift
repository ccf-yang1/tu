import Foundation
import SwiftUI

/// 全局状态。UI 只读这里；存档读写用同步的 SaveStore（数据量极小）。
@MainActor
final class AppModel: ObservableObject {
    enum Screen {
        case title
        case game
        case settings
    }

    @Published var screen: Screen = .title
    @Published var record: SaveRecord = SaveStore.load()
    @Published var toast: String?
    /// 本次会话里程（退出游戏时提交）
    @Published var sessionDistance: Double = 0
    @Published var sessionCrashes: Int = 0

    /// 是否从上次里程继续
    @Published var resumeFromLast: Bool = false

    func startGame(resume: Bool) {
        resumeFromLast = resume
        sessionDistance = resume ? record.lastSessionDistance : 0
        sessionCrashes = 0
        screen = .game
    }

    /// 游戏每帧回写里程 / 碰撞数，退出时由 commitSession 落盘
    func updateSession(distance: Double, crashes: Int) {
        sessionDistance = distance
        sessionCrashes = crashes
    }

    func commitSession() {
        var r = record
        r.totalDistance += sessionDistance
        r.totalCrashes += sessionCrashes
        r.bestDistance = max(r.bestDistance, sessionDistance)
        r.lastSessionDistance = sessionDistance
        SaveStore.save(r)
        record = r
    }

    func updateRecord(_ mutate: (inout SaveRecord) -> Void) {
        var r = record
        mutate(&r)
        SaveStore.save(r)
        record = r
    }

    func show(_ message: String) {
        toast = message
    }
}
