import SwiftUI
import SQLite3
import Darwin

/// 仅用于排查 TrollStore 环境下键盘扩展「完全访问」是否生效的诊断页。
/// 纯只读检测：不写系统数据库、不调用会崩溃的 TCC 写入接口，不影响正常使用。
struct DiagnosticsView: View {
    @State private var lines: [String] = []
    @State private var copied = false

    private let service = "kTCCServiceKeyboardNetwork"
    private let appID = "com.jianpan.aikeyboard"
    private let extID = "com.jianpan.aikeyboard.keyboard"
    private let tccPath = "/private/var/mobile/Library/TCC/TCC.db"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Button(copied ? "已复制" : "复制全部") {
                        UIPasteboard.general.string = lines.joined(separator: "\n")
                        copied = true
                    }
                    .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button("重新检测") {
                        copied = false
                        run()
                    }
                    .font(.system(size: 13, weight: .semibold))
                }
                Divider()
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)
        }
        .navigationTitle("键盘权限诊断")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { run() }
    }

    // MARK: - 检测

    private func run() {
        var out: [String] = []
        let fm = FileManager.default
        out.append("== 基本 ==")
        out.append("iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)")
        out.append("诊断页版本 v2.1（只读检测）")

        out.append("")
        out.append("== App Group 容器（主 App 视角） ==")
        if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID) {
            out.append("path=\(url.path)")
            out.append("writable=\(fm.isWritableFile(atPath: url.path))")
        } else {
            out.append("containerURL=nil")
        }

        out.append("")
        out.append("== TCC（键盘完全访问的真实存储） ==")
        out.append("service=\(service)")
        out.append("preflight(主 App)=\(preflightDescription(service))")
        out.append("app(\(appID))=\(tccGranted(service: service, bundleURL: Bundle.main.bundleURL))")
        out.append("ext(\(extID))=\(tccGranted(service: service, bundleURL: extBundleURL))")
        out.append("TCC.db 可见性：\(tccDBVisibility())")

        out.append("")
        out.append("== 键盘上报状态（来自键盘扩展最近一次显示时写入） ==")
        let kbDefaults = UserDefaults(suiteName: ConfigStore.appGroupID)
        let lastSeen = kbDefaults?.double(forKey: KeyboardStatus.lastSeenKey) ?? 0
        out.append("isAdded=\(KeyboardStatus.isAdded) 系统hasFullAccess=\(KeyboardStatus.rawHasFullAccess) 容器可写=\(KeyboardStatus.containerIsWritable) 有效放行=\(KeyboardStatus.hasFullAccess) lastSeen=\(lastSeen > 0 ? timeText(lastSeen) : "无")")

        out.append("")
        out.append("== 结论 ==")
        out.append(conclusion())

        out.append("")
        out.append("== TCC 授权信息（按 bundle 明细） ==")
        out.append("app(\(appID))=\(tccInfoForBundle(bundleURL: Bundle.main.bundleURL))")
        out.append("ext(\(extID))=\(tccInfoForBundle(bundleURL: extBundleURL))")

        out.append("")
        out.append("== 主 App 二进制 entitlements ==")
        let appBin = Bundle.main.executablePath ?? ""
        out.append(binaryEntitlementSummary(appBin, extraKeys: ["com.apple.private.tcc.manager"]))

        out.append("")
        out.append("== 键盘扩展二进制 entitlements ==")
        let extBin = extBundleURL.appendingPathComponent("KeyboardExtension").path
        out.append(binaryEntitlementSummary(extBin, extraKeys: []))

        lines = out
        copied = false
    }

    private func conclusion() -> String {
        let appG = tccGranted(service: service, bundleURL: Bundle.main.bundleURL) ?? false
        let extG = tccGranted(service: service, bundleURL: extBundleURL) ?? false
        let pre = preflightRaw(service)
        let kbRaw = KeyboardStatus.rawHasFullAccess
        let kbWrite = KeyboardStatus.containerIsWritable
        let kbEff = KeyboardStatus.hasFullAccess
        if appG && extG && kbEff && pre == 0 {
            return "→ 授权已生效：TCC 已记录 app/ext 授权，键盘端有效放行（系统hasFullAccess=\(kbRaw) 容器可写=\(kbWrite)），键盘内可直接联网生成。"
        }
        if appG && extG && !kbEff {
            return "→ TCC 已有授权，但键盘端尚未上报放行状态（或尚未切过键盘）。请到任意输入框切一次「AI 聊天键盘」，再回本页点「重新检测」。"
        }
        if appG && extG && pre != 0 {
            return "→ TCC 记录显示已授权，但本进程 preflight 未通过（raw=\(pre)）。请重启手机后再看。"
        }
        return "→ TCC 缺少对 app 或 ext 的授权记录。到 设置 → 通用 → 键盘 → AI 聊天键盘，把「允许完全访问」关闭再打开一次（写 TCC 只能由系统设置完成），然后切一次键盘，回本页点「重新检测」。"
    }

    // MARK: - TCC 读取

    private func tccHandle() -> UnsafeMutableRawPointer? {
        dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_NOW)
    }

    private func preflightRaw(_ service: String) -> Int32 {
        guard let h = tccHandle(), let sym = dlsym(h, "TCCAccessPreflight") else { return -1 }
        typealias Fn = @convention(c) (CFString, UnsafeRawPointer?) -> Int32
        let fn = unsafeBitCast(sym, to: Fn.self)
        return fn(service as CFString, nil)
    }

    private func preflightDescription(_ service: String) -> String {
        let r = preflightRaw(service)
        let text: String
        switch r {
        case 0: text = "已授权(0)"
        case 1: text = "拒绝/未授权(1)"
        case 2: text = "未决定(2)"
        case -1: text = "符号缺失"
        default: text = "未知(\(r))"
        }
        return "\(text) raw=\(r)"
    }

    private var extBundleURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("PlugIns/KeyboardExtension.appex")
    }

    /// 注意：TCCAccessCopyInformationForBundle 的参数是 CFBundleRef，不是 bundle id 字符串。
    private func tccInfoForBundle(bundleURL: URL) -> String {
        guard let h = tccHandle(), let sym = dlsym(h, "TCCAccessCopyInformationForBundle") else { return "符号缺失" }
        typealias Fn = @convention(c) (UnsafeRawPointer?) -> Unmanaged<CFArray>?
        let fn = unsafeBitCast(sym, to: Fn.self)
        guard let b = CFBundleCreate(kCFAllocatorDefault, bundleURL as CFURL) else { return "CFBundleCreate 失败" }
        guard let arr = fn(Unmanaged.passUnretained(b).toOpaque()) else { return "nil" }
        let value = arr.takeRetainedValue()
        let s = String(describing: value)
        return String(s.prefix(800))
    }

    private func tccGranted(service: String, bundleURL: URL) -> Bool? {
        guard let h = tccHandle(), let sym = dlsym(h, "TCCAccessCopyInformationForBundle") else { return nil }
        typealias Fn = @convention(c) (UnsafeRawPointer?) -> Unmanaged<CFArray>?
        let fn = unsafeBitCast(sym, to: Fn.self)
        guard let b = CFBundleCreate(kCFAllocatorDefault, bundleURL as CFURL) else { return nil }
        guard let arr = fn(Unmanaged.passUnretained(b).toOpaque())?.takeRetainedValue() else { return nil }
        let ns = arr as NSArray
        for case let item as NSDictionary in ns {
            if (item["kTCCInfoService"] as? String) == service {
                if let n = item["kTCCInfoGranted"] as? NSNumber { return n.boolValue }
                if let b = item["kTCCInfoGranted"] as? Bool { return b }
            }
        }
        return false
    }

    /// 仅用于说明当前进程是否能看到 TCC.db（TrollStore 非越狱环境通常不可见）
    private func tccDBVisibility() -> String {
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: tccPath)
        let readable = fm.isReadableFile(atPath: tccPath)
        var s = "exists=\(exists) readable=\(readable)"
        var db: OpaquePointer?
        let rc = sqlite3_open_v2(tccPath, &db, SQLITE_OPEN_READONLY, nil)
        if rc == SQLITE_OK, let handle = db {
            sqlite3_close(handle)
            s += " sqlite=ok"
        } else {
            let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "rc=\(rc)"
            if let handle = db { sqlite3_close(handle) }
            s += " sqlite=不可读(\(msg))"
        }
        return s
    }

    // MARK: - 其它

    private func timeText(_ t: Double) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private func binaryEntitlementSummary(_ path: String, extraKeys: [String]) -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return "无法读取二进制"
        }
        let text = String(decoding: data, as: UTF8.self)
        var keys = [
            "platform-application",
            "com.apple.private.security.no-sandbox",
            "com.apple.private.security.no-container",
            "com.apple.private.security.container-required",
            "com.apple.security.application-groups",
            "application-identifier",
            "get-task-allow"
        ]
        keys.append(contentsOf: extraKeys)
        return keys.map { "\($0)=\(text.contains($0) ? "有" : "无")" }.joined(separator: " · ")
    }
}
