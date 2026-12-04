import SwiftUI

/// 原生重写版本体验不佳，最终交付采用上游原网页离线内嵌方案：
/// WebKit 负责原始交互与动画，外层只提供快捷导航和署名。
struct RootView: View {
    var body: some View {
        WebShellView()
    }
}
