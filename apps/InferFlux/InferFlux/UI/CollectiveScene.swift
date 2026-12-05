import SwiftUI
import SceneKit

// MARK: - 状态

final class CollectiveModel: ObservableObject {
    @Published var op: CollectiveOp = .allreduce
    @Published var n: Int = 4
    @Published var step: Int = 0
    @Published var playing: Bool = false
    @Published var frameCount: Int = 3
    /// 每加一次，3D 视图重置视角
    @Published var resetToken: Int = 0
    /// 2D 平面 / 3D 透视
    @Published var viewMode: FluxViewMode = Probe.force3D ? .perspective3D : .planar2D
}

// MARK: - SceneKit 视图

struct CollectiveSceneView: UIViewRepresentable {
    @ObservedObject var model: CollectiveModel

    func makeUIView(context: Context) -> SCNView {
        let view = FluxSCNView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), options: nil)
        view.applyDefaults()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cameraNode
        context.coordinator.attachGestures(to: view)
        view.onLayout = { [weak coordinator = context.coordinator] size in
            coordinator?.updateViewport(size)
        }
        context.coordinator.start()
        context.coordinator.rebuild(op: model.op, n: model.n)
        if model.frameCount != context.coordinator.frameCount {
            DispatchQueue.main.async { model.frameCount = context.coordinator.frameCount }
        }
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.sync(model)
    }

    static func dismantleUIView(_ uiView: SCNView, coordinator: Coordinator) {
        coordinator.stop()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    // MARK: Coordinator

    final class Coordinator: NSObject {
        let scene = SCNScene()
        let cameraNode = SCNNode()

        private weak var model: CollectiveModel?

        private var cellNodes: [[SCNNode]] = []
        private var packetNodes: [SCNNode] = []
        private var labelRoot = SCNNode()

        private var frames: [CollectiveFrame] = []
        private(set) var step = 0
        private var fromStep = 0
        private var progress: Double = 1
        private var playing = false

        private var currentOp: CollectiveOp = .allreduce
        private var currentN = 4

        private var displayLink: CADisplayLink?
        private var lastTime: TimeInterval = 0
        private var advancing = false
        private var lastResetToken = 0

        private var yaw: Double = 0.16
        private var pitch: Double = 0.34
        private var distance: Double = 14
        private var viewSize = CGSize(width: 570, height: 402)

        private let colGap: Double = 2.4
        private let rowGap: Double = 1.45
        private let cellSize: Double = 0.82

        private static let gpuColors: [UInt32] = [
            0x4ea1ff, 0xf0a44a, 0x57d977, 0xc678dd,
            0xe5484d, 0x39c5cf, 0xe0b341, 0xff8fab,
        ]
        private static let partialColor: UInt32 = 0xe0a341
        private static let sumColor: UInt32 = 0x39c5cf
        private static let emptyColor: UInt32 = 0x2a3446

        var frameCount: Int { frames.count }

        init(model: CollectiveModel) {
            self.model = model
            super.init()
            buildScene()
        }

        // MARK: 场景

        private func buildScene() {
            scene.background.contents = UIColor(red: 0.078, green: 0.106, blue: 0.149, alpha: 1)

            let camera = SCNCamera()
            camera.fieldOfView = 50
            camera.zNear = 0.1
            camera.zFar = 600
            cameraNode.camera = camera
            scene.rootNode.addChildNode(cameraNode)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.color = UIColor.white
            ambient.intensity = 620
            let ambientNode = SCNNode()
            ambientNode.light = ambient
            scene.rootNode.addChildNode(ambientNode)

            let key = SCNLight()
            key.type = .directional
            key.color = UIColor.white
            key.intensity = 520
            let keyNode = SCNNode()
            keyNode.light = key
            keyNode.eulerAngles = SCNVector3(-0.7, 0.6, 0)
            scene.rootNode.addChildNode(keyNode)

            let fill = SCNLight()
            fill.type = .directional
            fill.color = UIColor(red: 0.75, green: 0.84, blue: 1, alpha: 1)
            fill.intensity = 240
            let fillNode = SCNNode()
            fillNode.light = fill
            fillNode.eulerAngles = SCNVector3(0.5, -0.9, 0)
            scene.rootNode.addChildNode(fillNode)

            scene.rootNode.addChildNode(labelRoot)
            updateCamera()
        }

        // MARK: 重建

        func rebuild(op: CollectiveOp, n: Int) {
            currentOp = op
            currentN = max(2, min(8, n))
            frames = CollectiveData.frames(op, n: currentN)
            step = 0
            fromStep = 0
            progress = 1
            advancing = false

            cellNodes.forEach { $0.forEach { $0.removeFromParentNode() } }
            cellNodes = []
            packetNodes.forEach { $0.removeFromParentNode() }
            packetNodes = []
            labelRoot.childNodes.forEach { $0.removeFromParentNode() }

            let N = currentN

            for g in 0..<N {
                var column: [SCNNode] = []
                for k in 0..<N {
                    let geo = SCNBox(width: cellSize, height: cellSize, length: cellSize,
                                     chamferRadius: 0.07)
                    let mat = SCNMaterial()
                    mat.lightingModel = .lambert
                    mat.diffuse.contents = Self.color(Self.emptyColor)
                    mat.emission.contents = UIColor.black
                    mat.emission.intensity = 0.45
                    mat.isDoubleSided = false
                    geo.materials = [mat]

                    let node = SCNNode(geometry: geo)
                    node.opacity = 0.12
                    node.position = SCNVector3(Self.colX(g, N, colGap), Self.rowY(k, N, rowGap), 0)
                    scene.rootNode.addChildNode(node)
                    column.append(node)
                }
                cellNodes.append(column)

                // 列底座
                let baseGeo = SCNBox(width: cellSize * 1.5, height: 0.12, length: cellSize * 1.5,
                                     chamferRadius: 0.04)
                let baseMat = SCNMaterial()
                baseMat.lightingModel = .lambert
                baseMat.diffuse.contents = UIColor(red: 0.11, green: 0.14, blue: 0.19, alpha: 1)
                baseGeo.materials = [baseMat]
                let base = SCNNode(geometry: baseGeo)
                base.position = SCNVector3(Self.colX(g, N, colGap),
                                           Self.rowY(N - 1, N, rowGap) - rowGap * 0.75, 0)
                scene.rootNode.addChildNode(base)

                // GPU 标签
                let label = Self.makeLabel("GPU \(g)",
                                           color: Self.color(Self.gpuColors[g % Self.gpuColors.count]))
                label.position = SCNVector3(Self.colX(g, N, colGap),
                                            Self.rowY(0, N, rowGap) + rowGap * 1.05, 0)
                labelRoot.addChildNode(label)
            }

            applyCells(1)
            distance = fitDistance(for: viewSize)
            updateCamera()
        }

        /// 整个立方体矩阵的包围盒（含底座和 GPU 标签）
        private var sceneHalf: (w: Double, h: Double) {
            let spanX = Double(currentN - 1) * colGap + cellSize
            let spanY = Double(currentN - 1) * rowGap + cellSize
            return (spanX / 2 + 0.5, spanY / 2 + 1.35)
        }

        private func fitDistance(for size: CGSize) -> Double {
            let half = sceneHalf
            let fit = CameraFit(fovDegrees: 50, margin: 1.16)
            // 俯视角会让画面在竖直方向额外占用，按比例补一点
            return fit.distance(halfWidth: half.w, halfHeight: half.h / max(0.4, cos(pitch)),
                                size: size)
        }

        func updateViewport(_ size: CGSize) {
            guard size.width > 1, size.height > 1 else { return }
            guard abs(size.width - viewSize.width) > 0.5
                    || abs(size.height - viewSize.height) > 0.5 else { return }
            viewSize = size
            distance = fitDistance(for: size)
            updateCamera()
        }

        private static func colX(_ g: Int, _ n: Int, _ gap: Double) -> Double {
            (Double(g) - Double(n - 1) / 2) * gap
        }

        private static func rowY(_ k: Int, _ n: Int, _ gap: Double) -> Double {
            (Double(n - 1) / 2 - Double(k)) * gap
        }

        private static var colorCache: [UInt32: UIColor] = [:]

        static func color(_ hex: UInt32) -> UIColor {
            if let cached = colorCache[hex] { return cached }
            let c = UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                            green: CGFloat((hex >> 8) & 0xFF) / 255,
                            blue: CGFloat(hex & 0xFF) / 255,
                            alpha: 1)
            colorCache[hex] = c
            return c
        }

        static func cellColor(_ origins: [Int]?, _ n: Int) -> UInt32 {
            guard let origins, !origins.isEmpty else { return emptyColor }
            if origins.count == 1 { return gpuColors[origins[0] % gpuColors.count] }
            if origins.count >= n { return sumColor }
            return partialColor
        }

        static func makeLabel(_ text: String, color: UIColor) -> SCNNode {
            let geo = SCNText(string: text, extrusionDepth: 0)
            geo.font = UIFont.systemFont(ofSize: 1, weight: .semibold)
            geo.flatness = 0.08
            geo.firstMaterial?.lightingModel = .constant
            geo.firstMaterial?.diffuse.contents = color
            geo.firstMaterial?.isDoubleSided = true

            let node = SCNNode(geometry: geo)
            let b = geo.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((b.min.x + b.max.x) / 2,
                                                   (b.min.y + b.max.y) / 2, 0)
            node.scale = SCNVector3(0.40, 0.40, 0.40)
            node.constraints = [SCNBillboardConstraint()]
            return node
        }

        // MARK: 同步

        func sync(_ model: CollectiveModel) {
            if model.op != currentOp || model.n != currentN {
                rebuild(op: model.op, n: model.n)
                if model.frameCount != frames.count { model.frameCount = frames.count }
                if model.step != 0 { model.step = 0 }
                return
            }
            if model.resetToken != lastResetToken {
                lastResetToken = model.resetToken
                resetCamera()
            }
            playing = model.playing
            if model.step != step {
                go(to: model.step, animate: true)
            }
        }

        func go(to target: Int, animate: Bool) {
            guard !frames.isEmpty else { return }
            let clamped = max(0, min(frames.count - 1, target))
            let previous = step
            step = clamped
            fromStep = animate ? previous : clamped
            progress = animate ? 0 : 1
            advancing = false
            rebuildPackets()
            if !animate { applyCells(1) }
        }

        // MARK: 包

        private func rebuildPackets() {
            packetNodes.forEach { $0.removeFromParentNode() }
            packetNodes = []
            guard !frames.isEmpty else { return }
            let target = frames[max(fromStep, step)]

            for flow in target.flows {
                let geo = SCNBox(width: cellSize * 0.5, height: cellSize * 0.5,
                                 length: cellSize * 0.5, chamferRadius: 0.05)
                let mat = SCNMaterial()
                mat.lightingModel = .constant
                let c = Self.color(Self.cellColor(flow.origins, currentN))
                mat.diffuse.contents = c
                mat.emission.contents = c
                mat.emission.intensity = 0.6
                geo.materials = [mat]

                let node = SCNNode(geometry: geo)
                node.opacity = 0
                node.position = SCNVector3(Self.colX(flow.from, currentN, colGap),
                                           Self.rowY(flow.row, currentN, rowGap), 0)
                scene.rootNode.addChildNode(node)
                packetNodes.append(node)
            }
        }

        // MARK: 帧驱动

        func start() {
            guard displayLink == nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }

        func stop() {
            displayLink?.invalidate()
            displayLink = nil
        }

        @objc private func tick(_ link: CADisplayLink) {
            let now = link.timestamp
            if lastTime == 0 { lastTime = now }
            let dt = min(0.05, max(0, now - lastTime))
            lastTime = now

            guard !frames.isEmpty else { return }

            if progress < 1 {
                progress = min(1, progress + dt / 1.05)
            } else if playing && !advancing {
                if step < frames.count - 1 {
                    advancing = true
                    go(to: step + 1, animate: true)
                    model?.step = step
                } else {
                    playing = false
                    model?.playing = false
                }
            }

            let e = Self.smooth(progress)
            applyCells(e)
            applyPackets(e)
        }

        private static func smooth(_ t: Double) -> Double {
            let x = min(1, max(0, t))
            return x * x * (3 - 2 * x)
        }

        private func applyCells(_ e: Double) {
            guard !frames.isEmpty, step < frames.count, fromStep < frames.count else { return }
            let target = frames[step].buf
            let source = frames[fromStep].buf
            let N = currentN

            for g in 0..<min(N, cellNodes.count) {
                for k in 0..<min(N, cellNodes[g].count) {
                    guard g < target.count, k < target[g].count,
                          g < source.count, k < source[g].count else { continue }
                    let t = target[g][k]
                    let s = source[g][k]
                    let node = cellNodes[g][k]
                    guard let mat = node.geometry?.firstMaterial else { continue }

                    var opacity: Double
                    var hex: UInt32
                    if t != nil && s == nil {
                        let a = Self.smooth(min(1, max(0, (e - 0.5) / 0.5)))
                        opacity = 0.12 + 0.88 * a
                        hex = a > 0 ? Self.cellColor(t, N) : Self.emptyColor
                    } else if t == nil && s != nil {
                        let a = Self.smooth(min(1, max(0, e / 0.5)))
                        opacity = 1 - 0.88 * a
                        hex = Self.cellColor(s, N)
                    } else if t != nil && s != nil {
                        opacity = 1
                        hex = e < 0.5 ? Self.cellColor(s, N) : Self.cellColor(t, N)
                    } else {
                        opacity = 0.12
                        hex = Self.emptyColor
                    }

                    node.opacity = CGFloat(opacity)
                    let ui = Self.color(hex)
                    mat.diffuse.contents = ui
                    mat.emission.contents = opacity > 0.15 ? ui : UIColor.black
                }
            }
        }

        private func applyPackets(_ e: Double) {
            guard !frames.isEmpty else { return }
            let target = frames[max(fromStep, step)]
            let forward = step >= fromStep
            let N = currentN

            for (i, node) in packetNodes.enumerated() where i < target.flows.count {
                let f = target.flows[i]
                let stagger = Double(i % 5) * 0.05
                let le = min(1, max(0, (e - stagger) / max(0.001, 1 - stagger)))
                let a = Self.colX(f.from, N, colGap)
                let b = Self.colX(f.to, N, colGap)
                let x0 = forward ? a : b
                let x1 = forward ? b : a
                let x = x0 + (x1 - x0) * le
                let y = Self.rowY(f.row, N, rowGap)
                node.position = SCNVector3(x, y, sin(le * .pi) * 0.6)
                node.opacity = (e >= 1 || e <= 0) ? 0 : CGFloat(sin(le * .pi) * 0.95)
            }
        }

        // MARK: 相机

        private func updateCamera() {
            let cp = cos(pitch), sp = sin(pitch)
            cameraNode.position = SCNVector3(distance * cp * sin(yaw),
                                             distance * sp,
                                             distance * cp * cos(yaw))
            cameraNode.look(at: SCNVector3(0, 0, 0),
                            up: SCNVector3(0, 1, 0),
                            localFront: SCNVector3(0, 0, -1))
        }

        func attachGestures(to view: SCNView) {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.minimumNumberOfTouches = 1
            pan.maximumNumberOfTouches = 1
            view.addGestureRecognizer(pan)

            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            view.addGestureRecognizer(pinch)

            let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
            doubleTap.numberOfTapsRequired = 2
            view.addGestureRecognizer(doubleTap)
        }

        @objc private func handlePan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            yaw -= Double(t.x) * 0.008
            pitch = min(1.40, max(-0.15, pitch + Double(t.y) * 0.006))
            g.setTranslation(.zero, in: g.view)
            updateCamera()
        }

        @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
            let fit = fitDistance(for: viewSize)
            distance = min(fit * 2.2, max(fit * 0.45, distance / Double(g.scale)))
            g.scale = 1
            updateCamera()
        }

        @objc private func handleDoubleTap() {
            resetCamera()
        }

        func resetCamera() {
            yaw = 0.16
            pitch = 0.34
            distance = fitDistance(for: viewSize)
            updateCamera()
        }
    }
}
