import Foundation
import SwiftUI

/// 只服务于 CI 与本地排障：用启动参数直接把某个页面推上导航栈，
/// 方便在模拟器里截图检查渲染结果。Release 包完全不受影响。
enum Probe {
    /// -probe collective / attention
    static var target: String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-probe"), i + 1 < args.count {
            return args[i + 1]
        }
        return nil
        #else
        return nil
        #endif
    }

    /// SIMCTL_CHILD_FLUX_HUD=1 时，3D 页角上显示实际尺寸与节点数。
    static var hud: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["FLUX_HUD"] == "1"
        #else
        return false
        #endif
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
