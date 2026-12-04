import UIKit

/// 只锁竖屏。3D 页面需要横屏时，改 `Orientation.lock(to:)` 并请求几何更新。
enum Orientation {
    /// 当前允许的方向。AppDelegate 从这里读。
    static var mask: UIInterfaceOrientationMask = .portrait

    static func lock(to mask: UIInterfaceOrientationMask) {
        Orientation.mask = mask
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }

        // errorHandler 必须给：请求失败时（系统开了竖屏锁定、转场未结束等）
        // 不传 handler 会直接抛异常把 App 干掉。
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
            print("[Orientation] 转向 \(mask.rawValue) 失败：\(error.localizedDescription)")
        }
        scene.keyWindow?.rootViewController?
            .setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    /// 让系统重新询问一次支持的方向（不主动转）。
    static func refresh() {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .forEach { $0.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?)
    -> UIInterfaceOrientationMask {
        Orientation.mask
    }
}

extension UIApplication {
    func endEditing() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
