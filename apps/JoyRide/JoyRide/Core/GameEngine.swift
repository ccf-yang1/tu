import Foundation

/// 纯逻辑的游戏引擎：不依赖 UIKit/SwiftUI，可在 Linux 侧做类型检查。
/// 每帧由 UI 调用 step(dt:)，引擎推进状态并返回 GameSnapshot。
final class GameEngine {
    /// 一屏纵向大约代表多少米，决定场景滚动快慢
    private let metersPerScreen = 120.0
    /// 车在屏幕上的固定纵向位置（归一化）
    private let carY = 0.62

    private(set) var distance: Double = 0
    private(set) var speed: Double = 0
    private(set) var carX: Double = 0.5
    private(set) var carAngle: Double = 0
    private(set) var crashCount: Int = 0
    private(set) var obstacles: [Obstacle] = []
    private(set) var crashSerial: Int = 0
    private(set) var lastCrashLabel: String = ""
    private(set) var themeSerial: Int = 0

    var steer: Steer = .none
    var sensitivity: Double = 1.0

    private var nextSpawnAt: Double = 40
    private var crashCooldown: Double = 0
    private var themeIndex: Int = 0

    /// 开始新的一程。startDistance 用于「继续上次」。
    func reset(startDistance: Double = 0) {
        distance = max(0, startDistance)
        speed = 0
        carX = 0.5
        carAngle = 0
        crashCount = 0
        obstacles = []
        crashSerial = 0
        lastCrashLabel = ""
        nextSpawnAt = distance + 40
        crashCooldown = 0
        themeIndex = Int(max(0, distance) / 2000)
        themeSerial = 0
    }

    /// 推进一帧。dt 会被截断，避免后台回来瞬移。
    func step(dt: Double) {
        let delta = min(max(dt, 0), 0.05)

        // 速度：目标 62，撞击后掉到 18 再缓慢恢复
        let targetSpeed = 62.0
        speed += (targetSpeed - speed) * min(1, delta * 0.9)
        if speed < 0 { speed = 0 }

        // 里程
        distance += speed / 3.6 * delta

        // 转向
        let direction: Double
        switch steer {
        case .left: direction = -1
        case .right: direction = 1
        case .none: direction = 0
        }
        carX = min(0.90, max(0.10, carX + direction * delta * 0.55 * sensitivity))
        let targetAngle = direction * 12
        carAngle += (targetAngle - carAngle) * min(1, delta * 8)

        // 场景滚动
        let scroll = (speed / 3.6) * delta / metersPerScreen
        var idx = 0
        while idx < obstacles.count {
            obstacles[idx].y += scroll
            if obstacles[idx].vx != 0 {
                obstacles[idx].x += obstacles[idx].vx * delta
                if obstacles[idx].x < 0.06 || obstacles[idx].x > 0.94 {
                    obstacles[idx].vx *= -1
                }
            }
            if obstacles[idx].y > 1.25 {
                obstacles.remove(at: idx)
            } else {
                idx += 1
            }
        }

        // 生成新障碍（每隔一段距离来一组，保证左右都有可走空间）
        if distance >= nextSpawnAt {
            spawnWave()
            nextSpawnAt = distance + Double.random(in: 45...95)
        }

        // 主题轮换
        let newThemeIndex = Int(distance / 2000)
        if newThemeIndex != themeIndex {
            themeIndex = newThemeIndex
            themeSerial += 1
        }

        // 碰撞检测（近似 AABB）
        crashCooldown = max(0, crashCooldown - delta)
        if crashCooldown == 0 {
            let carHalfW = 0.055
            let carHalfH = 0.075
            for ob in obstacles {
                if ob.y > 0.20 && ob.y < 1.05,
                   abs(ob.y - carY) < (ob.height / 2 + carHalfH),
                   abs(ob.x - carX) < (ob.width / 2 + carHalfW) {
                    crashCount += 1
                    crashSerial += 1
                    lastCrashLabel = ob.label
                    speed = 18
                    crashCooldown = 0.7
                    obstacles.removeAll { $0.id == ob.id }
                    break
                }
            }
        }
    }

    private func spawnWave() {
        let count = Int.random(in: 1...2)
        for _ in 0..<count {
            let roll = Double.random(in: 0...1)
            let kind: Obstacle.Kind = roll < 0.45 ? .tree : (roll < 0.75 ? .shop : .car)
            let width: Double = kind == .shop ? 0.13 : 0.10
            let height: Double = kind == .shop ? 0.11 : 0.12
            let x = Double.random(in: 0.14...0.86)
            let vx = kind == .car ? Double.random(in: -0.06...0.06) : 0
            obstacles.append(Obstacle(
                id: UUID(),
                kind: kind,
                x: x,
                y: -0.08,
                width: width,
                height: height,
                vx: vx
            ))
        }
    }

    func snapshot() -> GameSnapshot {
        GameSnapshot(
            distance: distance,
            speed: speed,
            carX: carX,
            carAngle: carAngle,
            theme: Theme.theme(atDistance: distance),
            crashCount: crashCount,
            obstacles: obstacles,
            crashSerial: crashSerial,
            lastCrashLabel: lastCrashLabel,
            themeSerial: themeSerial
        )
    }
}
