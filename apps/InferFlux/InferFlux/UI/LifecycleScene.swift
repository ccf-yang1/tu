import SwiftUI
import SceneKit
import simd

// MARK: - 模型

final class LifecycleModel: ObservableObject {
    @Published var step: Int = 0
    @Published var playing: Bool = false
    @Published var resetToken: Int = 0
    @Published var viewMode: FluxViewMode = Probe.force2D ? .planar2D : .perspective3D

    var steps: [LifecycleStep] { LifecycleData.steps() }
}

// MARK: - SceneKit 视图

/// 两层楼：上层 Prefill 一次并行吃完整段 prompt，下层 Decode 一次只走一个 token。
/// 右侧 KV 塔随上下文长高，左侧是请求入口与并行维度。
struct LifecycleSceneView: UIViewRepresentable {
    @ObservedObject var model: LifecycleModel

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
        let camera = OrbitCamera(fov: 44)

        private weak var model: LifecycleModel?
        private var nodes: [String: SCNNode] = [:]
        private var labels: [String: SCNNode] = [:]
        private var flowNodes: [SCNNode] = []

        private var stepIndex = 0
        private var lastResetToken = 0
        private var displayLink: CADisplayLink?
        private var playing = false
        private var timer: Double = 0

        init(model: LifecycleModel) {
            self.model = model
            super.init()
            build()
        }

        // MARK: 场景

        private func build() {
            scene.background.contents = UIColor(red: 0.078, green: 0.106, blue: 0.149, alpha: 1)
            addLights()

            camera.target = SCNVector3(-0.6, 1.0, 0)
            camera.halfWidth = 8.7
            camera.halfHeight = 5.8
            camera.yaw = 0.10
            camera.pitch = 0.24
            camera.refit(CGSize(width: 570, height: 402))
            scene.rootNode.addChildNode(camera.node)

            buildPrefill()
            buildDecode()
            buildSide()
            buildLinks()

            apply(step: 0, animated: false)
        }

        private func addLights() {
            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.color = UIColor.white
            ambient.intensity = 720
            let an = SCNNode(); an.light = ambient; scene.rootNode.addChildNode(an)

            let key = SCNLight()
            key.type = .directional
            key.color = UIColor.white
            key.intensity = 520
            let kn = SCNNode(); kn.light = key; kn.eulerAngles = SCNVector3(-0.75, 0.5, 0)
            scene.rootNode.addChildNode(kn)

            let fill = SCNLight()
            fill.type = .directional
            fill.color = UIColor(red: 0.72, green: 0.82, blue: 1, alpha: 1)
            fill.intensity = 280
            let fn = SCNNode(); fn.light = fill; fn.eulerAngles = SCNVector3(0.45, -1.0, 0)
            scene.rootNode.addChildNode(fn)
        }

        // MARK: 上层 Prefill

        private func buildPrefill() {
            addSlab("PREFILL", x: 0.4, y: 3.15, w: 15.6, d: 5.0, color: 0x1b2739)

            for (i, name) in LifecycleData.prefillTokens.enumerated() {
                addCube(name, x: -6.0 + Double(i) * 1.15, y: 4.05, z: 0,
                        size: 0.82, color: 0x4ea1ff)
            }

            addCube("ATTN_P", x: -0.7, y: 4.05, z: 0, size: 1.45, color: 0xc678dd)
            addCube("OUT_P", x: 1.9, y: 4.05, z: 0, size: 0.95, color: 0x39c5cf)

            addLabel("lbl_prefill", "Prefill", at: SCNVector3(-7.0, 5.05, 0))
            addLabel("lbl_attn_p", "Attention", at: SCNVector3(-0.7, 5.05, 0))
        }

        // MARK: 下层 Decode

        private func buildDecode() {
            addSlab("DECODE", x: 0.4, y: -3.15, w: 15.6, d: 5.0, color: 0x1b2739)

            addCube("TOK_D", x: -6.0, y: -2.3, z: 0, size: 0.82, color: 0x4ea1ff)
            addCube("ATTN_D", x: -3.4, y: -2.3, z: 0, size: 1.15, color: 0xc678dd)
            addCube("MOE", x: -0.5, y: -2.3, z: 0, size: 1.35, color: 0x57d977)
            addCube("OUT_D", x: 5.2, y: -2.3, z: 0, size: 0.9, color: 0x39c5cf)

            // 专家网格：2×2×2 代表 256 专家里的 top-8
            let experts = SCNNode()
            experts.name = "EXPERTS"
            for ix in 0..<2 {
                for iy in 0..<2 {
                    for iz in 0..<2 {
                        let geo = SCNBox(width: 0.34, height: 0.34, length: 0.34, chamferRadius: 0.05)
                        let mat = SCNMaterial()
                        mat.lightingModel = .lambert
                        mat.diffuse.contents = Self.color(0x2f7a44)
                        geo.materials = [mat]
                        let n = SCNNode(geometry: geo)
                        n.position = SCNVector3(Double(ix) * 0.4 - 0.2,
                                                Double(iy) * 0.4 - 0.2,
                                                Double(iz) * 0.4 - 0.2)
                        experts.addChildNode(n)
                    }
                }
            }
            experts.position = SCNVector3(2.0, -2.3, 0)
            scene.rootNode.addChildNode(experts)
            nodes["EXPERTS"] = experts

            addLabel("lbl_decode", "Decode", at: SCNVector3(-7.0, -1.35, 0))
            addLabel("lbl_moe", "MoE top-8 / 256", at: SCNVector3(1.3, -1.35, 0))
        }

        // MARK: 侧栏元素

        private func buildSide() {
            // 请求入口
            let sphere = SCNSphere(radius: 0.62)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.contents = Self.color(0xe0b341)
            sphere.materials = [mat]
            let req = SCNNode(geometry: sphere)
            req.name = "REQ"
            req.position = SCNVector3(-8.4, 1.0, 0)
            scene.rootNode.addChildNode(req)
            nodes["REQ"] = req

            // KV 塔
            for (i, name) in LifecycleData.kvBlocks.enumerated() {
                addCube(name, x: 7.0, y: -0.6 + Double(i) * 1.35, z: 0,
                        size: 1.15, color: 0x8f7fd8)
            }
            addLabel("lbl_kv", "KV Cache", at: SCNVector3(7.0, 3.9, 0))

            // 并行维度
            addPin("TP", x: -8.4, y: -2.4, color: 0x4ea1ff, label: "TP")
            addPin("EP", x: -8.4, y: -4.4, color: 0x57d977, label: "EP")
            addPin("DP", x: -8.4, y: 4.6, color: 0xf0a44a, label: "DP")

            // 投机解码
            addCube("SPEC", x: 4.6, y: 6.2, z: 0, size: 0.8, color: 0xe5484d)
            addLabel("lbl_spec", "投机解码", at: SCNVector3(4.6, 7.05, 0))
        }

        // MARK: 连线

        private func buildLinks() {
            // 请求扇出到 Prefill 的每个 token
            for i in 0..<LifecycleData.prefillTokens.count {
                addCylinder(from: SCNVector3(-8.0, 1.4, 0),
                            to: SCNVector3(-6.0 + Double(i) * 1.15, 3.7, 0),
                            color: 0x33405a, radius: 0.025)
            }
            // Prefill 输出 → KV
            addCylinder(from: SCNVector3(2.5, 4.05, 0), to: SCNVector3(6.4, 1.4, 0),
                        color: 0x33405a, radius: 0.03)
            // Prefill 落到 Decode
            addCylinder(from: SCNVector3(1.9, 3.5, 0), to: SCNVector3(0.4, -2.6, 0),
                        color: 0x33405a, radius: 0.03)
            // Decode 输出 → KV
            addCylinder(from: SCNVector3(5.6, -2.3, 0), to: SCNVector3(6.4, -0.9, 0),
                        color: 0x33405a, radius: 0.03)
        }

        // MARK: 几何小工具

        private func addSlab(_ name: String, x: Double, y: Double, w: Double, d: Double,
                             color: UInt32) {
            let geo = SCNBox(width: CGFloat(w), height: 0.16, length: CGFloat(d),
                             chamferRadius: 0.12)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.contents = Self.color(color)
            geo.materials = [mat]
            let node = SCNNode(geometry: geo)
            node.name = name
            node.position = SCNVector3(x, y, 0)
            scene.rootNode.addChildNode(node)
            nodes[name] = node

            // 边缘描线，让平台边界更清楚
            let edge = SCNBox(width: CGFloat(w), height: 0.02, length: CGFloat(d),
                              chamferRadius: 0.12)
            let em = SCNMaterial()
            em.lightingModel = .constant
            em.diffuse.contents = Self.color(0x2d3c52)
            edge.materials = [em]
            let en = SCNNode(geometry: edge)
            en.position = SCNVector3(0, 0.09, 0)
            node.addChildNode(en)
        }

        private func addCube(_ name: String, x: Double, y: Double, z: Double,
                             size: Double, color: UInt32) {
            let geo = SCNBox(width: CGFloat(size), height: CGFloat(size), length: CGFloat(size),
                             chamferRadius: 0.07)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.contents = Self.color(color)
            mat.emission.contents = UIColor.black
            geo.materials = [mat]
            let node = SCNNode(geometry: geo)
            node.name = name
            node.position = SCNVector3(x, y, z)
            scene.rootNode.addChildNode(node)
            nodes[name] = node
        }

        private func addPin(_ name: String, x: Double, y: Double, color: UInt32, label: String) {
            let geo = SCNCylinder(radius: 0.22, height: 0.9)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.contents = Self.color(color)
            geo.materials = [mat]
            let node = SCNNode(geometry: geo)
            node.name = name
            node.position = SCNVector3(x, y, 0)
            scene.rootNode.addChildNode(node)
            nodes[name] = node
            addLabel("lbl_\(name)", label, at: SCNVector3(x, y - 0.85, 0))
        }

        private func addCylinder(from a: SCNVector3, to b: SCNVector3,
                                 color: UInt32, radius: CGFloat) {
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
            flowNodes.append(node)
        }

        private func addLabel(_ key: String, _ text: String, at pos: SCNVector3) {
            let geo = SCNText(string: text, extrusionDepth: 0)
            geo.font = UIFont.systemFont(ofSize: 1, weight: .medium)
            geo.flatness = 0.1
            geo.firstMaterial?.lightingModel = .constant
            geo.firstMaterial?.diffuse.contents = UIColor(red: 0.64, green: 0.71, blue: 0.80, alpha: 1)
            geo.firstMaterial?.isDoubleSided = true

            let node = SCNNode(geometry: geo)
            let b = geo.boundingBox
            node.pivot = SCNMatrix4MakeTranslation((b.min.x + b.max.x) / 2,
                                                   (b.min.y + b.max.y) / 2, 0)
            node.scale = SCNVector3(0.26, 0.26, 0.26)
            node.position = pos
            node.constraints = [SCNBillboardConstraint()]
            scene.rootNode.addChildNode(node)
            labels[key] = node
        }

        // MARK: 高亮

        func apply(step: Int, animated: Bool) {
            let list = LifecycleData.steps()
            guard !list.isEmpty else { return }
            stepIndex = max(0, min(list.count - 1, step))
            let focus = list[stepIndex].focus

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.30 : 0
            for (name, node) in nodes {
                let on = focus.contains(name)
                node.opacity = on ? 1 : 0.24
                setEmission(node, on ? 0.5 : 0)
            }
            for (key, node) in labels {
                let bare = key.replacingOccurrences(of: "lbl_", with: "")
                node.opacity = (focus.contains(bare) || focus.contains(key)) ? 1 : 0.32
            }
            for link in flowNodes {
                link.opacity = 0.5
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

        func sync(_ model: LifecycleModel) {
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
            timer += link.targetTimestamp - link.timestamp
            if timer > 3.2 {
                timer = 0
                let list = LifecycleData.steps()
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
