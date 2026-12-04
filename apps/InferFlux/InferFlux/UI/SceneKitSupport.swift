import SwiftUI
import SceneKit

/// SceneKit 在 SwiftUI 里的几个经典坑，这里统一兜住：
///
/// 1. `SCNView` 没有 intrinsicContentSize。放进 `VStack` / `GeometryReader`
///    时 SwiftUI 有可能先按 0 尺寸布局，SceneKit 的渲染器就不会启动，
///    结果是一块纯背景色的黑框。
/// 2. 视图被移出再移回窗口（旋转、导航转场）后，渲染循环可能处于暂停态。
/// 3. 相机必须按视口宽高比重新取值，否则横屏 / 竖屏互相切换后
///    内容要么跑出画面，要么缩成中间一小条。
final class FluxSCNView: SCNView {
    override var intrinsicContentSize: CGSize {
        CGSize(width: 320, height: 240)
    }

    /// 视口尺寸变化回调（去抖后）。Coordinator 用它重算相机距离。
    var onLayout: ((CGSize) -> Void)?

    private var lastReported: CGSize = .zero

    /// 在 makeUIView 里调用一次。不重写 init，避免和 SCNView 的
    /// `init(frame:options:)` 默认参数打架。
    func applyDefaults() {
        backgroundColor = UIColor(red: 0.078, green: 0.106, blue: 0.149, alpha: 1)
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        rendersContinuously = true
        isPlaying = true
        allowsCameraControl = false
        contentMode = .scaleToFill
        isUserInteractionEnabled = true
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.defaultLow, for: .vertical)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0.5, bounds.height > 0.5 else { return }
        if !isPlaying { isPlaying = true }

        let size = bounds.size
        if abs(size.width - lastReported.width) > 0.5
            || abs(size.height - lastReported.height) > 0.5 {
            lastReported = size
            SceneStats.shared.report(self)
            onLayout?(size)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        if !isPlaying { isPlaying = true }
        setNeedsDisplay()
        if bounds.width > 0.5, bounds.height > 0.5 {
            onLayout?(bounds.size)
        }
    }
}

/// 排障用：把 3D 视图的真实尺寸、方向和场景节点数报给浮层。
/// 只在 FLUX_HUD=1 的 Debug 包里显示，正式包完全没有这条路径。
final class SceneStats: ObservableObject {
    static let shared = SceneStats()

    @Published private(set) var text = "…"

    private var last = ""

    func report(_ view: SCNView) {
        let nodes = view.scene?.rootNode.childNodes.count ?? -1
        let o = view.window?.windowScene?.interfaceOrientation
        let dir: String
        switch o {
        case .landscapeLeft: dir = "横左"
        case .landscapeRight: dir = "横右"
        case .portrait: dir = "竖"
        case .portraitUpsideDown: dir = "倒竖"
        default: dir = "?"
        }
        let t = "\(Int(view.bounds.width))×\(Int(view.bounds.height)) · \(dir) · \(nodes)n"
        guard t != last else { return }
        last = t
        DispatchQueue.main.async { self.text = t }
    }
}

/// 按视口宽高比算「刚好装下这块包围盒」的相机距离。
/// 竖屏窄、横屏宽都会自动适配，不会再把模型顶出画面。
struct CameraFit {
    let fovDegrees: Double
    let margin: Double

    init(fovDegrees: Double = 44, margin: Double = 1.12) {
        self.fovDegrees = fovDegrees
        self.margin = margin
    }

    func distance(halfWidth: Double, halfHeight: Double, size: CGSize) -> Double {
        guard size.width > 1, size.height > 1 else { return 30 }
        let vfov = fovDegrees * .pi / 180
        let aspect = max(0.3, min(3.2, Double(size.width / size.height)))
        let hfov = 2 * atan(tan(vfov / 2) * aspect)
        let dV = max(0.001, halfHeight) / tan(vfov / 2)
        let dH = max(0.001, halfWidth) / tan(hfov / 2)
        return max(4, max(dV, dH) * margin)
    }
}
