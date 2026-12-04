import SwiftUI
import SceneKit

/// SceneKit 在 SwiftUI 里的两个经典坑，这里统一兜住：
///
/// 1. `SCNView` 没有 intrinsicContentSize。放进 `VStack` / `GeometryReader`
///    时 SwiftUI 有可能先按 0 尺寸布局，SceneKit 的渲染器就不会启动，
///    结果是一块纯背景色的黑框——看起来就是「3D 完全没画出来」。
///    给它一个非零的 intrinsic size，并在 layout 后确认 `isPlaying`。
/// 2. 视图被移出再移回窗口（旋转、导航转场）后，渲染循环可能处于暂停态。
///    `didMoveToWindow` 里重新打开。
final class FluxSCNView: SCNView {
    /// 给 SwiftUI 一个合理的初始尺寸，避免 0 尺寸导致渲染器不初始化。
    override var intrinsicContentSize: CGSize {
        CGSize(width: 320, height: 240)
    }

    override init(frame: CGRect, options: [String: Any]? = nil) {
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 240), options: options)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        backgroundColor = UIColor(red: 0.078, green: 0.106, blue: 0.149, alpha: 1)
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        rendersContinuously = true
        isPlaying = true
        allowsCameraControl = false
        contentMode = .scaleToFill
        isUserInteractionEnabled = true
        // 不让 SwiftUI 的尺寸协商把它压扁
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.defaultLow, for: .vertical)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0.5, bounds.height > 0.5 else { return }
        if !isPlaying { isPlaying = true }
        SceneStats.shared.report(self)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        if !isPlaying { isPlaying = true }
        setNeedsDisplay()
        SceneStats.shared.report(self)
    }
}

/// 排障用：把 3D 视图的真实尺寸和场景节点数报给浮层。
/// 只在 FLUX_HUD=1 的 Debug 包里显示，正式包完全没有这条路径。
final class SceneStats: ObservableObject {
    static let shared = SceneStats()

    @Published private(set) var text = "…"

    private var last = ""

    func report(_ view: SCNView) {
        let nodes = view.scene?.rootNode.childNodes.count ?? -1
        let t = "\(Int(view.bounds.width))×\(Int(view.bounds.height)) · \(nodes) n"
        guard t != last else { return }
        last = t
        DispatchQueue.main.async { self.text = t }
    }
}
