import SwiftUI
import SceneKit
import simd

// MARK: - 通用轨道相机

final class OrbitCamera: NSObject {
    let node = SCNNode()
    var yaw: Double = 0.10
    var pitch: Double = 0.26
    var distance: Double = 30
    var fitDistance: Double = 30

    /// 看向的场景中心
    var target = SCNVector3(1.8, -1.9, 0)
    /// 场景包围盒半宽 / 半高，用来算刚好装下的距离
    var halfWidth: Double = 15.6
    var halfHeight: Double = 4.3

    private let fitter = CameraFit(fovDegrees: 42, margin: 1.14)

    init(fov: Double) {
        super.init()
        let camera = SCNCamera()
        camera.fieldOfView = fov
        camera.zNear = 0.1
        camera.zFar = 2000
        node.camera = camera
        update()
    }

    func attach(to view: SCNView, doubleTapTarget: Any? = nil, doubleTapAction: Selector? = nil) {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        if let target = doubleTapTarget, let action = doubleTapAction {
            let tap = UITapGestureRecognizer(target: target, action: action)
            tap.numberOfTapsRequired = 2
            view.addGestureRecognizer(tap)
        }
    }

    func update() {
        let cp = cos(pitch), sp = sin(pitch)
        node.position = SCNVector3(Double(target.x) + distance * cp * sin(yaw),
                                   Double(target.y) + distance * sp,
                                   Double(target.z) + distance * cp * cos(yaw))
        node.look(at: target, up: SCNVector3(0, 1, 0),
                  localFront: SCNVector3(0, 0, -1))
    }

    /// 视口换了（旋转 / 首次布局）就重新取景，别让内容缩成中间一条。
    func refit(_ size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        fitDistance = fitter.distance(halfWidth: halfWidth,
                                      halfHeight: halfHeight / max(0.4, cos(pitch)),
                                      size: size)
        distance = fitDistance
        update()
    }

    func reset() {
        yaw = 0.10
        pitch = 0.26
        distance = fitDistance
        update()
    }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: g.view)
        yaw -= Double(t.x) * 0.008
        pitch = min(1.30, max(-0.10, pitch + Double(t.y) * 0.006))
        g.setTranslation(.zero, in: g.view)
        update()
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        distance = min(fitDistance * 2.4, max(fitDistance * 0.4, distance / Double(g.scale)))
        g.scale = 1
        update()
    }
}

// MARK: - 模型

final class AttentionModel: ObservableObject {
    @Published var mode: AttentionMode = .gqa
    @Published var tp: Int = 1
    @Published var step: Int = 0
    @Published var playing: Bool = false
    @Published var resetToken: Int = 0
    @Published var viewMode: FluxViewMode = Probe.force2D ? .planar2D : .perspective3D

    var steps: [AttentionStep] { AttentionData.steps(mode) }
}

// MARK: - 场景

struct AttentionSceneView: UIViewRepresentable {
    @ObservedObject var model: AttentionModel

    func makeUIView(context: Context) -> SCNView {
        let view = FluxSCNView(frame: CGRect(x: 0, y: 0, width: 320, height: 240), options: nil)
        view.applyDefaults()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera.node
        context.coordinator.camera.attach(to: view,
                                          doubleTapTarget: context.coordinator,
                                          doubleTapAction: #selector(Coordinator.handleDoubleTap))
        view.onLayout = { [weak coordinator = context.coordinator] size in
            coordinator?.camera.refit(size)
        }
        context.coordinator.start()
        context.coordinator.rebuild(mode: model.mode, tp: model.tp)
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
        let camera = OrbitCamera(fov: 42)

        private weak var model: AttentionModel?
        private var nodes: [String: SCNNode] = [:]
        private var labels: [String: SCNNode] = [:]
        private var links: [SCNNode] = []
        private var allNodes: [SCNNode] = []

        private var mode: AttentionMode = .gqa
        private var tp = 1
        private var stepIndex = 0
        private var lastResetToken = 0
        private var displayLink: CADisplayLink?
        private var playing = false
        private var stepTimer: Double = 0

        private let seq = 4
        private let hq = 4

        init(model: AttentionModel) {
            self.model = model
            super.init()
            buildScene()
        }

        private func buildScene() {
            scene.background.contents = UIColor(red: 0.078, green: 0.106, blue: 0.149, alpha: 1)

            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.color = UIColor.white
            ambient.intensity = 700
            let an = SCNNode(); an.light = ambient; scene.rootNode.addChildNode(an)

            let key = SCNLight()
            key.type = .directional
            key.color = UIColor.white
            key.intensity = 460
            let kn = SCNNode(); kn.light = key; kn.eulerAngles = SCNVector3(-0.8, 0.5, 0)
            scene.rootNode.addChildNode(kn)

            let fill = SCNLight()
            fill.type = .directional
            fill.color = UIColor(red: 0.72, green: 0.82, blue: 1, alpha: 1)
            fill.intensity = 260
            let fn = SCNNode(); fn.light = fill; fn.eulerAngles = SCNVector3(0.4, -1.0, 0)
            scene.rootNode.addChildNode(fn)

            scene.rootNode.addChildNode(camera.node)
        }

        // MARK: 构建

        func rebuild(mode: AttentionMode, tp: Int) {
            self.mode = mode
            self.tp = max(1, min(4, tp))
            stepIndex = 0
            nodes.forEach { $0.value.removeFromParentNode() }
            nodes = [:]
            labels.forEach { $0.value.removeFromParentNode() }
            labels = [:]
            links.forEach { $0.removeFromParentNode() }
            links = []
            allNodes = []

            buildPipeline()

            camera.refit(CGSize(width: 570, height: 402))
            apply(step: stepIndex, animated: false)
        }

        private let colX: [Double] = [-12.0, -9.4, -6.8, -4.2, -1.6, 0.8, 3.2, 5.8, 8.4, 10.8, 13.2, 15.6]

        private func buildPipeline() {
            let hkv = mode.kvHeads(qHeads: hq)

            // ① 输入 X
            addMatrix("X", x: colX[0], rows: seq, cols: 4, color: 0x8b98a9, label: "输入 X")

            // ② 三个权重
            addMatrix("WQ", x: colX[1], rows: 4, cols: 4, color: 0x2f5f9e, label: "W_Q")
            addMatrix("WK", x: colX[2], rows: 4, cols: hkv == 1 ? 1 : (hkv == 2 ? 2 : 4),
                      color: 0x9e6b2f, label: "W_K")
            addMatrix("WV", x: colX[3], rows: 4, cols: hkv == 1 ? 1 : (hkv == 2 ? 2 : 4),
                      color: 0x2f7a44, label: "W_V")

            // ③ Q / K / V 头
            addHeads("Q", x: colX[4], count: hq, color: 0x4ea1ff, label: "Q 头 ×\(hq)")
            addHeads("K", x: colX[5], count: hkv, color: 0xf0a44a, label: "K 头 ×\(hkv)")
            addHeads("V", x: colX[6], count: hkv, color: 0x57d977, label: "V 头 ×\(hkv)")

            // ④ 分数 / 权重（躺平）
            addGrid("SCORE", x: colX[7], n: seq, color: 0xe5484d, label: "分数 QKᵀ")
            addGrid("PROB", x: colX[8], n: seq, color: 0xc678dd, label: "softmax 权重")

            // ⑤ context
            addHeads("C", x: colX[9], count: hq, color: 0x8f7fd8, label: "context ×\(hq)")

            // ⑥ o_proj + 输出
            addMatrix("WO", x: colX[10], rows: 4, cols: 4, color: 0x2f7a80, label: "W_O")
            addMatrix("OUT", x: colX[11], rows: seq, cols: 4, color: 0x39c5cf, label: "注意力输出")

            // ⑦ 残差 + MLP（回程，沿 U 形走）
            addMatrix("RES1", x: colX[11], y: -2.6, rows: seq, cols: 4, color: 0xe0b341, label: "残差①")
            addBlock("MUP", x: 12.0, y: -5.0, w: 1.9, h: 1.3, d: 1.9, color: 0x2f7a44, label: "gate_up_proj")
            addBlock("MINTER", x: 8.4, y: -5.0, w: 1.9, h: 1.3, d: 1.9, color: 0x57d977, label: "SiluAndMul")
            addBlock("MDN", x: 4.8, y: -5.0, w: 1.9, h: 1.3, d: 1.9, color: 0x2f7a80, label: "down_proj")
            addMatrix("RES2", x: 1.2, y: -5.0, rows: seq, cols: 4, color: 0x39c5cf, label: "残差② / 层输出")

            addLinks()
            addFlowLines()
        }

        private func addMatrix(_ name: String, x: Double, y: Double = 0,
                               rows: Int, cols: Int, color: UInt32, label: String) {
            let cell: Double = 0.40
            let gap: Double = 0.06
            let group = SCNNode()
            group.name = name

            for r in 0..<rows {
                for c in 0..<cols {
                    let geo = SCNBox(width: CGFloat(cell), height: CGFloat(cell),
                                     length: CGFloat(cell), chamferRadius: 0.03)
                    let mat = SCNMaterial()
                    mat.lightingModel = .lambert
                    let ui = Self.color(color)
                    mat.diffuse.contents = ui
                    mat.emission.contents = UIColor.black
                    geo.materials = [mat]
                    let node = SCNNode(geometry: geo)
                    node.position = SCNVector3(
                        x,
                        y + (Double(r) - Double(rows - 1) / 2) * (cell + gap),
                        (Double(c) - Double(cols - 1) / 2) * (cell + gap)
                    )
                    group.addChildNode(node)
                }
            }
            scene.rootNode.addChildNode(group)
            nodes[name] = group
            allNodes.append(group)
            addLabel(name, text: label, at: SCNVector3(x, y + Double(rows) * 0.22 + 0.62, 0))
        }

        private func addHeads(_ prefix: String, x: Double, count: Int, color: UInt32, label: String) {
            let geo = SCNBox(width: 0.52, height: 0.46, length: 0.46, chamferRadius: 0.05)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            let ui = Self.color(color)
            mat.diffuse.contents = ui
            mat.emission.contents = UIColor.black
            geo.materials = [mat]

            for i in 0..<count {
                let node = SCNNode(geometry: geo)
                node.name = "\(prefix)\(i)"
                node.position = SCNVector3(x, (Double(i) - Double(count - 1) / 2) * 0.62, 0)
                scene.rootNode.addChildNode(node)
                nodes["\(prefix)\(i)"] = node
                allNodes.append(node)
            }
            addLabel(prefix, text: label, at: SCNVector3(x, Double(count) * 0.31 + 0.62, 0))
        }

        private func addGrid(_ name: String, x: Double, n: Int, color: UInt32, label: String) {
            let cell: Double = 0.42
            let group = SCNNode()
            for r in 0..<n {
                for c in 0..<n {
                    let h = 0.45
                    let geo = SCNBox(width: CGFloat(cell), height: CGFloat(h),
                                     length: CGFloat(cell), chamferRadius: 0.02)
                    let mat = SCNMaterial()
                    mat.lightingModel = .lambert
                    mat.diffuse.contents = Self.color(color)
                    mat.emission.contents = UIColor.black
                    geo.materials = [mat]
                    let node = SCNNode(geometry: geo)
                    node.position = SCNVector3(
                        x + (Double(c) - Double(n - 1) / 2) * (cell + 0.05),
                        0,
                        (Double(r) - Double(n - 1) / 2) * (cell + 0.05)
                    )
                    // 权重网格：越靠近对角线越高，示意"注意自己"
                    let weight = (r == c) ? 1.0 : 0.40
                    node.scale = SCNVector3(1, CGFloat(weight), 1)
                    group.addChildNode(node)
                }
            }
            scene.rootNode.addChildNode(group)
            nodes[name] = group
            allNodes.append(group)
            addLabel(name, text: label, at: SCNVector3(x, 0.75, 0))
        }

        private func addBlock(_ name: String, x: Double, y: Double,
                              w: Double, h: Double, d: Double, color: UInt32, label: String) {
            let geo = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d),
                             chamferRadius: 0.06)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.contents = Self.color(color)
            mat.emission.contents = UIColor.black
            geo.materials = [mat]
            let node = SCNNode(geometry: geo)
            node.position = SCNVector3(x, y, 0)
            scene.rootNode.addChildNode(node)
            nodes[name] = node
            allNodes.append(node)
            addLabel(name, text: label, at: SCNVector3(x, y + h / 2 + 0.5, 0))
        }

        private func addLabel(_ key: String, text: String, at pos: SCNVector3) {
            let geo = SCNText(string: text, extrusionDepth: 0)
            geo.font = UIFont.systemFont(ofSize: 1, weight: .medium)
            geo.flatness = 0.1
            geo.firstMaterial?.lightingModel = .constant
            geo.firstMaterial?.diffuse.contents = UIColor(red: 0.62, green: 0.68, blue: 0.76, alpha: 1)
            geo.firstMaterial?.isDoubleSided = true

            let node = SCNNode(geometry: geo)
            let b = geo.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((b.min.x + b.max.x) / 2,
                                                   (b.min.y + b.max.y) / 2, 0)
            node.scale = SCNVector3(0.40, 0.40, 0.40)
            node.position = pos
            node.constraints = [SCNBillboardConstraint()]
            node.name = "label_\(key)"
            scene.rootNode.addChildNode(node)
            labels[key] = node
            allNodes.append(node)
        }

        private func addLinks() {
            let hkv = mode.kvHeads(qHeads: hq)
            for q in 0..<hq {
                let g = AttentionData.groupOf(qIndex: q, mode: mode)
                let kIndex = min(hkv - 1, g)
                let qNode = nodes["Q\(q)"]
                let kNode = nodes["K\(kIndex)"]
                let vNode = nodes["V\(kIndex)"]
                if let qp = qNode?.position, let kp = kNode?.position {
                    addCylinder(from: SCNVector3(qp.x - 0.3, qp.y, 0),
                                to: SCNVector3(kp.x + 0.3, kp.y, 0),
                                color: 0xf0a44a, radius: 0.018)
                }
                if let qp = qNode?.position, let vp = vNode?.position {
                    addCylinder(from: SCNVector3(qp.x - 0.3, qp.y, 0),
                                to: SCNVector3(vp.x + 0.3, vp.y, 0),
                                color: 0x57d977, radius: 0.018)
                }
            }
        }

        private func addFlowLines() {
            let pairs: [(Double, Double, Double, Double, UInt32)] = [
                (colX[10], 0, colX[11], 0, 0x2d3646),
                (colX[11], 0, colX[11], -2.6, 0x2d3646),
                (colX[11], -2.6, 12.0, -5.0, 0x2d3646),
                (12.0, -5.0, 8.4, -5.0, 0x2d3646),
                (8.4, -5.0, 4.8, -5.0, 0x2d3646),
                (4.8, -5.0, 1.2, -5.0, 0x2d3646),
            ]
            for p in pairs {
                addCylinder(from: SCNVector3(p.0, p.1, 0),
                            to: SCNVector3(p.2, p.3, 0),
                            color: p.4, radius: 0.02)
            }
        }

        private func addCylinder(from a: SCNVector3, to b: SCNVector3, color: UInt32, radius: CGFloat) {
            let dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z
            let len = sqrt(dx * dx + dy * dy + dz * dz)
            guard len > 0.001 else { return }

            let geo = SCNCylinder(radius: radius, height: CGFloat(len))
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            mat.diffuse.contents = Self.color(color)
            geo.materials = [mat]

            let node = SCNNode(geometry: geo)
            node.position = SCNVector3((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
            let dir = SIMD3<Float>(dx, dy, dz)
            node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0),
                                              to: simd_normalize(dir))
            scene.rootNode.addChildNode(node)
            links.append(node)
        }

        // MARK: 高亮

        func apply(step: Int, animated: Bool) {
            let list = AttentionData.steps(mode)
            guard !list.isEmpty else { return }
            stepIndex = max(0, min(list.count - 1, step))
            let focus = list[stepIndex].focus

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.32 : 0

            for (name, node) in nodes {
                let on = focus.contains(name)
                node.opacity = on ? 1 : 0.26
                setEmission(node, on ? 0.55 : 0)
            }
            for (key, node) in labels {
                node.opacity = focus.contains(key) ? 1 : 0.30
            }
            for link in links {
                link.opacity = 0.55
            }
            SCNTransaction.commit()
        }

        private func setEmission(_ node: SCNNode, _ value: CGFloat) {
            if !node.childNodes.isEmpty {
                for c in node.childNodes { setEmission(c, value) }
                return
            }
            guard let geo = node.geometry else { return }
            for m in geo.materials {
                m.emission.intensity = value
                if let d = m.diffuse.contents as? UIColor {
                    m.emission.contents = value > 0 ? d : UIColor.black
                }
            }
        }

        // MARK: 同步与播放

        func sync(_ model: AttentionModel) {
            if model.mode != mode || model.tp != tp {
                rebuild(mode: model.mode, tp: model.tp)
                if model.step != 0 { model.step = 0 }
                return
            }
            if model.resetToken != lastResetToken {
                lastResetToken = model.resetToken
                camera.reset()
            }
            playing = model.playing
            if model.step != stepIndex {
                apply(step: model.step, animated: true)
            }
        }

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
            guard playing, let model else { return }
            stepTimer += link.targetTimestamp - link.timestamp
            if stepTimer > 3.2 {
                stepTimer = 0
                let list = AttentionData.steps(mode)
                if stepIndex < list.count - 1 {
                    apply(step: stepIndex + 1, animated: true)
                    model.step = stepIndex
                } else {
                    playing = false
                    model.playing = false
                }
            }
        }

        @objc func handleDoubleTap() {
            camera.reset()
        }

        static func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                    green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}
