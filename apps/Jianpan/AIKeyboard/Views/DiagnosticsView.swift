import SwiftUI

/// 仅用于排查 TrollStore 环境下键盘扩展「完全访问」为何不生效的诊断页。
/// 不参与业务逻辑，不影响正常使用。
struct DiagnosticsView: View {
    @State private var lines: [String] = []
    @State private var copied = false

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
                    Button("重新检测") { run() }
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

    private func run() {
        var out: [String] = []
        let fm = FileManager.default
        out.append("== 基本 ==")
        out.append("iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)")

        // 1. 主 App 安装后的二进制里是否保留了 entitlements
        out.append("")
        out.append("== 主 App 二进制 entitlements ==")
        let appBin = Bundle.main.executablePath ?? ""
        out.append("path=\(appBin)")
        out.append(binaryEntitlementSummary(appBin))

        // 2. 键盘扩展二进制（安装后）是否保留了 entitlements
        out.append("")
        out.append("== 键盘扩展二进制 entitlements ==")
        let extDir = Bundle.main.bundleURL.appendingPathComponent("PlugIns/KeyboardExtension.appex")
        let extBin = extDir.appendingPathComponent("KeyboardExtension").path
        out.append("exists=\(fm.fileExists(atPath: extBin))")
        out.append("path=\(extBin)")
        if fm.fileExists(atPath: extBin) {
            out.append(binaryEntitlementSummary(extBin))
            if let info = NSDictionary(contentsOf: extDir.appendingPathComponent("Info.plist")) as? [String: Any],
               let ext = info["NSExtension"] as? [String: Any],
               let attrs = ext["NSExtensionAttributes"] as? [String: Any] {
                out.append("RequestsOpenAccess=\(String(describing: attrs["RequestsOpenAccess"] ?? "nil"))")
            }
        }

        // 3. App Group 容器
        out.append("")
        out.append("== App Group 容器（主 App 视角） ==")
        if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID) {
            out.append("path=\(url.path)")
            out.append("writable=\(fm.isWritableFile(atPath: url.path))")
        } else {
            out.append("containerURL=nil")
        }

        // 4. 键盘相关系统文件
        out.append("")
        out.append("== /var/mobile/Library/Keyboard ==")
        listDir("/var/mobile/Library/Keyboard", into: &out)
        out.append("")
        out.append("== /var/mobile/Library/Preferences 中键盘/输入相关 plist ==")
        let prefDir = "/var/mobile/Library/Preferences"
        let hints = ["keyboard", "textinput", "uikit", "inputmode", "preferences"]
        if let names = try? fm.contentsOfDirectory(atPath: prefDir) {
            for name in names.sorted() {
                let lower = name.lowercased()
                guard lower.hasSuffix(".plist"), hints.contains(where: { lower.contains($0) }) else { continue }
                let path = prefDir + "/" + name
                let size = (try? fm.attributesOfItem(atPath: path)[.size] as? NSNumber)?.intValue ?? 0
                guard size < 2_000_000 else {
                    out.append("\(name)  (\(size) bytes, skipped)")
                    continue
                }
                guard let dict = NSDictionary(contentsOfFile: path) else {
                    out.append("\(name)  (读取失败)")
                    continue
                }
                var hits: [String] = []
                collectMatches(dict, path: "", into: &hits)
                if hits.isEmpty {
                    out.append("\(name)  keys=\(dict.count)  无匹配")
                } else {
                    out.append("\(name)  keys=\(dict.count)  命中 \(hits.count) 条：")
                    out.append(contentsOf: hits.prefix(30))
                }
            }
        } else {
            out.append("无法列出 \(prefDir)")
        }

        // 5. 专门读取 com.apple.keyboard.preferences 的完整内容
        out.append("")
        out.append("== com.apple.keyboard.preferences 全文 ==")
        let kbPref = prefDir + "/com.apple.keyboard.preferences.plist"
        if let dict = NSDictionary(contentsOfFile: kbPref) {
            out.append(String(describing: dict))
        } else {
            out.append("不存在或无法读取")
        }

        lines = out
    }

    private func listDir(_ path: String, into out: inout [String]) {
        let fm = FileManager.default
        if let names = try? fm.contentsOfDirectory(atPath: path) {
            out.append("files=\(names.count)")
            for n in names.sorted().prefix(40) {
                let p = path + "/" + n
                let size = (try? fm.attributesOfItem(atPath: p)[.size] as? NSNumber)?.intValue ?? 0
                out.append("  \(n)  \(size)b")
            }
        } else {
            out.append("无法读取")
        }
    }

    private func binaryEntitlementSummary(_ path: String) -> String {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
            return "无法读取二进制"
        }
        // 直接扫描二进制里的 entitlement 键名（XML / DER / 二进制 plist 都含明文字符串）
        let text = String(decoding: data, as: UTF8.self)
        let keys = [
            "platform-application",
            "com.apple.private.security.no-sandbox",
            "com.apple.private.security.no-container",
            "com.apple.private.security.container-required",
            "com.apple.security.application-groups",
            "application-identifier",
            "get-task-allow"
        ]
        var parts: [String] = []
        for k in keys {
            parts.append("\(k)=\(text.contains(k) ? "有" : "无")")
        }
        if let r = text.range(of: "<key>com.apple.security.application-groups</key>") {
            let tail = text[r.upperBound...].prefix(160)
            let cleaned = tail.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
            parts.append("groups段=\(cleaned)")
        }
        return parts.joined(separator: " · ")
    }

    private func collectMatches(_ value: Any, path: String, into hits: inout [String]) {
        if let dict = value as? [String: Any] {
            for (k, v) in dict {
                let childPath = path.isEmpty ? k : path + "." + k
                let kl = k.lowercased()
                if kl.contains("jianpan") || kl.contains("aikeyboard") || kl.contains("openaccess") || kl.contains("fullaccess") {
                    hits.append("  [key] \(childPath) = \(String(describing: v).prefix(200))")
                }
                if let s = v as? String, s.lowercased().contains("jianpan") || s.lowercased().contains("aikeyboard") {
                    hits.append("  [val] \(childPath) = \(s.prefix(120))")
                }
                collectMatches(v, path: childPath, into: &hits)
            }
        } else if let arr = value as? [Any] {
            for (i, v) in arr.enumerated() {
                collectMatches(v, path: "\(path)[\(i)]", into: &hits)
            }
        }
    }
}
