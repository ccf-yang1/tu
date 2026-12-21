import Foundation
import UIKit
import SwiftUI

/// 用 CADisplayLink 每帧驱动引擎，并把快照发布给 Canvas。
@MainActor
final class GameLoop: NSObject, ObservableObject {
    @Published var snapshot = GameSnapshot()
    let engine = GameEngine()

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private(set) var running = false

    var sensitivity: Double = 1.0 {
        didSet { engine.sensitivity = sensitivity }
    }

    func start(startDistance: Double) {
        engine.reset(startDistance: startDistance)
        engine.sensitivity = sensitivity
        snapshot = engine.snapshot()
        last = 0
        if link == nil {
            link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link?.add(to: .main, forMode: .common)
        }
        link?.isPaused = false
        running = true
    }

    func pause() {
        link?.isPaused = true
        running = false
    }

    func resume() {
        last = 0
        link?.isPaused = false
        running = true
    }

    func stop() {
        link?.invalidate()
        link = nil
        running = false
    }

    @objc private func tick(_ sender: CADisplayLink) {
        let now = sender.timestamp
        let dt = last == 0 ? 1.0 / 60.0 : now - last
        last = now
        engine.step(dt: dt)
        snapshot = engine.snapshot()
    }
}
