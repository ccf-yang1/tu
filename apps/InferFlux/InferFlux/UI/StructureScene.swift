import SwiftUI
import SceneKit

// MARK: - 模型

final class StructureModel: ObservableObject {
    @Published var step: Int = 0
    @Published var playing: Bool = false
    @Published var resetToken: Int = 0

    var steps: [StructureStep] { StructureData.steps() }
}

// MARK: - SceneKit 视图

/// 左侧 48 层主干层塔，中间 256 专家（一格 4 个），右下 8 卡部署拓扑。
struct StructureSceneView: UIViewRepresentable {
    @ObservedObject var model: StructureModel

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

        private weak var model: StructureModel?
        private var nodes: [String: SCNNode] = [:]
        private var labels: [String: SCNNode] = [:]
        private var expertCells: [SCNNode] = []

        private var stepIndex = 0
        private var lastResetToken = 0
        private var displayLink: CADisplayLink?
        private var playing = false
        private var timer: Double = 0

        init(model: StructureModel) {
            self.model = model
            super.init()
            build()
        }

        private func build() {
            scene.background.contents = UIColor(red: 0.078, green: 0.106, blue: 0.149, alpha: 1)
            addLights()

            camera.target = SCNVector3(0.6, 0.2, 0)
            camera.halfWidth = 7.4
            camera.halfHeight = 5.0
            camera.yaw = 0.26
            camera.pitch = 0.30
            camera.refit(CGSize(width: 570, height: 402))
            scene.rootNode.addChildNode(camera.node)

            buildStem()
            buildMoE()
            buildDeployment()

            apply(step: 0, animated: false)
        }

        private func addLights() {
            let ambient = SCNLight()
            ambient.type = .ambient
            ambient.color = UIColor.white
            ambient.intensity = 700
            let an = SCNNode(); an.light = ambient; scene.rootNode.addChildNode(an)

            let key = SCNLight()
            key.type = .directional
            key.color = UIColor.white
            key.intensity = 540
            let kn = SCNNode(); kn.light = key; kn.eulerAngles = SCNVector3(-0.7, 0.55, 0)
            scene.rootNode.addChildNode(kn)

            let fill = SCNLight()
            fill.type = .directional
            fill.color = UIColor(red: 0.72, green: 0.82, blue: 1, alpha: 1)
            fill.intensity = 300
            let fn = SCNNode(); fn.light = fill; fn.eulerAngles = SCNVector3(0.4, -1.0, 0)
            scene.rootNode.addChildNode(fn)
        }

        // MARK: 层塔

        private func buildStem() {
            let baseX: Double = -3.4
            let bottom: Double = -3.6
            let step: Double = 0.152

            // 嵌入底座
            let embGeo = SCNBox(width: 2.9, height: 0.26, length: 2.9, chamferRadius: 0.08)
            let embMat = SCNMaterial()
            embMat.lightingModel = .lambert
            embMat.diffuse.contents = Self.color(0xe0b341)
            embGeo.materials = [embMat]
            let emb = SCNNode(geometry: embGeo)
            emb.name = "EMB"
            emb.position = SCNVector3(baseX, bottom - 0.3, 0)
            scene.rootNode.addChildNode(emb)
            nodes["EMB"] = emb
            addLabel("lbl_emb", "embedding", at: SCNVector3(baseX, bottom - 0.95, 0))

            let full = Set(StructureData.fullAttentionIndices)

            for i in 0..<StructureData.layers {
                let isFull = full.contains(i)
                let geo = SCNBox(width: 2.5, height: 0.105, length: 2.5, chamferRadius: 0.04)
                let mat = SCNMaterial()
                mat.lightingModel = .lambert
                mat.diffuse.contents = Self.color(isFull ? 0x4ea1ff : 0x27405c)
                mat.emission.contents = UIColor.black
                geo.materials = [mat]

                let node = SCNNode(geometry: geo)
                let name = "L\(i)"
                node.name = name
                node.position = SCNVector3(baseX, bottom + 0.06 + Double(i) * step, 0)
                scene.rootNode.addChildNode(node)
                nodes[name] = node
            }

            // 塔顶输出
            let outGeo = SCNBox(width: 2.1, height: 0.22, length: 2.1, chamferRadius: 0.06)
            let outMat = SCNMaterial()
            outMat.lightingModel = .lambert
            outMat.diffuse.contents = Self.color(0x39c5cf)
            outGeo.materials = [outMat]
            let out = SCNNode(geometry: outGeo)
            out.name = "OUT"
            out.position = SCNVector3(baseX, bottom + 0.2 + Double(StructureData.layers) * step, 0)
            scene.rootNode.addChildNode(out)
            nodes["OUT"] = out

            addLabel("lbl_stem", "48 层主干", at: SCNVector3(baseX, bottom + 0.2 + Double(StructureData.layers) * step + 0.6, 0))
            addLabel("lbl_full", "亮蓝 = 全注意力 9 层", at: SCNVector3(baseX, bottom - 1.55, 0))
        }

        // MARK: MoE

        private func buildMoE() {
            let grid = SCNNode()
            grid.name = "MOE"
            let side = 8
            let cell: Double = 0.40
            let gap: Double = 0.09

            for r in 0..<side {
                for c in 0..<side {
                    let geo = SCNBox(width: cell, height: cell, length: cell, chamferRadius: 0.04)
                    let mat = SCNMaterial()
                    mat.lightingModel = .lambert
                    mat.diffuse.contents = Self.color(0x2f7a44)
                    mat.emission.contents = UIColor.black
                    geo.materials = [mat]
                    let n = SCNNode(geometry: geo)
                    n.position = SCNVector3(
                        (Double(c) - Double(side - 1) / 2) * (cell + gap),
                        (Double(r) - Double(side - 1) / 2) * (cell + gap),
                        0
                    )
                    grid.addChildNode(n)
                    expertCells.append(n)
                }
            }
            grid.position = SCNVector3(1.6, 0.4, 0)
            scene.rootNode.addChildNode(grid)
            nodes["EXPERTS"] = grid

            addLabel("lbl_moe", "256 专家 · top-8", at: SCNVector3(1.6, 2.6, 0))
            addLabel("lbl_exp", "一格 = 4 专家", at: SCNVector3(1.6, -2.35, 0))
        }

        // MARK: 8 卡部署

        private func buildDeployment() {
            let originX: Double = 5.6
            let originY: Double = -2.5

            for i in 0..<8 {
                let col = i % 2
                let row = i / 2
                let geo = SCNBox(width: 0.85, height: 0.62, length: 0.85, chamferRadius: 0.06)
                let mat = SCNMaterial()
                mat.lightingModel = .lambert
                mat.diffuse.contents = Self.color(0x37506e)
                mat.emission.contents = UIColor.black
                geo.materials = [mat]
                let node = SCNNode(geometry: geo)
                let name = "GPU\(i)"
                node.name = name
                node.position = SCNVector3(originX + Double(col) * 1.0,
                                           originY + Double(row) * 0.95, 0)
                scene.rootNode.addChildNode(node)
                nodes[name] = node
            }

            addLabel("lbl_gpu", "8 卡部署", at: SCNVector3(5.95, 1.5, 0))
            addPin("TP", x: 4.6, y: 1.0, color: 0x4ea1ff, label: "TP")
            addPin("EP", x: 4.6, y: 0.1, color: 0x57d977, label: "EP")
            addPin("DP", x: 4.6, y: -0.8, color: 0xf0a44a, label: "DP")
        }

        private func addPin(_ name: String, x: Double, y: Double, color: UInt32, label: String) {
            let geo = SCNCylinder(radius: 0.12, height: 0.5)
            let mat = SCNMaterial()
            mat.lightingModel = .lambert
            mat.diffuse.contents = Self.color(color)
            geo.materials = [mat]
            let node = SCNNode(geometry: geo)
            node.name = name
            node.position = SCNVector3(x, y, 0)
            scene.rootNode.addChildNode(node)
            nodes[name] = node
            addLabel("lbl_\(name)", label, at: SCNVector3(x, y - 0.48, 0))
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
            let list = StructureData.steps()
            guard !list.isEmpty else { return }
            stepIndex = max(0, min(list.count - 1, step))
            let focus = list[stepIndex].focus

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.32 : 0

            for (name, node) in nodes where name != "EXPERTS" {
                let on = focus.contains(name)
                node.opacity = on ? 1 : 0.20
                setEmission(node, on ? 0.55 : 0)
            }

            // 专家网格：亮起 part 比例的格子，模拟 top-8 只激活少量专家
            let moeOn = focus.contains("EXPERTS") || focus.contains("MOE")
            for (i, cell) in expertCells.enumerated() {
                let picked = moeOn && (i % 7 == 0 || i % 11 == 0)
                cell.opacity = moeOn ? (picked ? 1 : 0.42) : 0.12
                setEmission(cell, picked ? 0.8 : 0)
            }
            if let grid = nodes["EXPERTS"] {
                grid.opacity = moeOn ? 1 : 0.28
            }

            for (key, node) in labels {
                let bare = key.replacingOccurrences(of: "lbl_", with: "")
                node.opacity = (focus.contains(bare) || focus.contains(key)) ? 1 : 0.30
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

        func sync(_ model: StructureModel) {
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
            if timer > 3.4 {
                timer = 0
                let list = StructureData.steps()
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
