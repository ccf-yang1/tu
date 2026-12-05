import Foundation
import SwiftUI

/// 只服务于 CI 与本地排障：用启动参数直接把某个页面推上导航栈，
/// 方便在模拟器里截图检查渲染结果。Release 包完全不受影响。
enum Probe {
    /// -probe collective / attention
    static var target: String? {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-probe"), i + 1 < args.count {
            return args[i + 1]
        }
        return nil
    }

    /// 默认已是 2D 平面；-probe3d 时强制切到 3D 透视，供 CI 验证 3D 未被破坏。
    static var force3D: Bool {
        ProcessInfo.processInfo.arguments.contains("-probe3d")
    }

    /// SIMCTL_CHILD_FLUX_HUD=1 时，3D 页角上显示实际尺寸与节点数。
    static var hud: Bool {
        ProcessInfo.processInfo.environment["FLUX_HUD"] == "1"
    }
}

/// 3D 页的排障浮层：报告 SceneKit 视图真实尺寸与场景节点数。
struct SceneHUDBadge: View {
    @ObservedObject private var stats = SceneStats.shared

    var body: some View {
        Text(stats.text)
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.yellow)
            .padding(5)
            .background(Color.black.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
