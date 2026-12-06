import Foundation

/// 仅用于 CI 截图验证：`-probe <page>` 直接落到指定页。
enum Probe {
    static var target: String? {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-probe"), i + 1 < args.count {
            return args[i + 1]
        }
        return nil
    }
}
