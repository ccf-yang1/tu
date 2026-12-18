import SwiftUI
import SQLite3
import Darwin

/// 仅用于排查 TrollStore 环境下键盘扩展「完全访问」为何不生效的诊断页。
/// 不参与业务逻辑，不影响正常使用。
struct DiagnosticsView: View {
    @State private var lines: [String] = []
    @State private var copied = false
    @State private var busy = false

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
                    Button("重新检测") { run() }
                        .font(.system(size: 13, weight: .semibold))
                }
                Button {
                    runRepair()
                } label: {
                    Text(busy ? "正在写入…" : "写入键盘网络授权（实验）")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy)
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
        out.append(tccDBReadSummary())

        out.append("")
        out.append("== TCC 授权信息（按 bundle） ==")
        // 注意：TCCAccessCopyInformationForBundle 的参数是 CFBundleRef，不是 bundle id 字符串
        out.append("app(\(appID))=\(tccInfoForBundle(bundleURL: Bundle.main.bundleURL))")
        out.append("ext(\(extID))=\(tccInfoForBundle(bundleURL: extBundleURL))")

        out.append("")
        out.append("== 主 App 二进制 entitlements ==")
        let appBin = Bundle.main.executablePath ?? ""
        out.append(binaryEntitlementSummary(appBin, extraKeys: ["com.apple.private.tcc.manager"]))

        out.append("")
        out.append("== 键盘扩展二进制 entitlements ==")
        let extDir = Bundle.main.bundleURL.appendingPathComponent("PlugIns/KeyboardExtension.appex")
        let extBin = extDir.appendingPathComponent("KeyboardExtension").path
        out.append(binaryEntitlementSummary(extBin, extraKeys: []))

        if let group = fm.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID),
           let last = try? String(contentsOf: group.appendingPathComponent("diag-repair.log"), encoding: .utf8), !last.isEmpty {
            out.append("")
            out.append("== 上次写入日志 ==")
            out.append(contentsOf: last.split(separator: "\n").map(String.init))
        }

        lines = out
    }

    private func tccDBReadSummary() -> String {
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: tccPath)
        let readable = fm.isReadableFile(atPath: tccPath)
        let writable = fm.isWritableFile(atPath: tccPath)
        var head = "db exists=\(exists) readable=\(readable) writable=\(writable)"
        if let attrs = try? fm.attributesOfItem(atPath: tccPath) {
            let mode = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
            let owner = (attrs[.ownerAccountID] as? NSNumber)?.intValue ?? -1
            head += " mode=\(String(mode, radix: 8)) owner=\(owner)"
        }
        guard exists else { return head + "\n(无 TCC.db)" }

        var db: OpaquePointer?
        var openedPath = tccPath
        if sqlite3_open_v2(tccPath, &db, SQLITE_OPEN_READONLY, nil) != SQLITE_OK {
            // 直读失败则复制一份到临时目录再读
            let tmp = NSTemporaryDirectory() + "tcc-copy.db"
            try? FileManager.default.removeItem(atPath: tmp)
            var copied = (try? fm.copyItem(atPath: tccPath, toPath: tmp)) != nil
            for suffix in ["-wal", "-shm"] {
                if fm.fileExists(atPath: tccPath + suffix) {
                    try? fm.copyItem(atPath: tccPath + suffix, toPath: tmp + suffix)
                }
            }
            if copied, sqlite3_open_v2(tmp, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK {
                openedPath = tmp
            } else {
                copied = false
                let msg = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
                if db != nil { sqlite3_close(db) }
                return head + "\n直读失败：\(msg)，复制副本也失败"
            }
        }
        defer { sqlite3_close(db) }

        var rows: [String] = []
        let sql = "SELECT service, client, client_type, auth_value, auth_reason, flags, indirect_object_identifier, last_modified, length(csreq) FROM access WHERE service LIKE '%Keyboard%' OR client LIKE '%jianpan%' OR client LIKE '%aikeyboard%' ORDER BY service, client LIMIT 60;"
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                func col(_ i: Int32) -> String {
                    guard let c = sqlite3_column_text(stmt, i) else { return "NULL" }
                    return String(cString: c)
                }
                rows.append("  \(col(0)) | client=\(col(1)) | type=\(col(2)) | auth=\(col(3)) | reason=\(col(4)) | flags=\(col(5)) | indObj=\(col(6)) | last=\(col(7)) | csreqLen=\(col(8))")
            }
        } else {
            let msg = sqlite3_errmsg(db).map { String(cString: $0) } ?? "unknown"
            rows.append("  查询失败：\(msg)")
        }
        if let stmt { sqlite3_finalize(stmt) }

        // 顺便看服务总数与名称，确认服务名是否存在
        var services: [String] = []
        var stmt2: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT DISTINCT service FROM access WHERE service LIKE '%Keyboard%' LIMIT 20;", -1, &stmt2, nil) == SQLITE_OK {
            while sqlite3_step(stmt2) == SQLITE_ROW {
                if let c = sqlite3_column_text(stmt2, 0) { services.append(String(cString: c)) }
            }
        }
        if let stmt2 { sqlite3_finalize(stmt2) }

        var lines = [head]
        if openedPath != tccPath { lines.append("（读取自副本）") }
        lines.append("keyboard 相关服务：\(services.isEmpty ? "无" : services.joined(separator: ", "))")
        if rows.isEmpty {
            lines.append("匹配行：无（没有任何 kTCCServiceKeyboardNetwork 或本 App 的记录）")
        } else {
            lines.append("匹配行 \(rows.count) 条：")
            lines.append(contentsOf: rows)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - 修复

    private func runRepair() {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            let out = repair()
            DispatchQueue.main.async {
                busy = false
                lines = out
                UIPasteboard.general.string = out.joined(separator: "\n")
                copied = true
            }
        }
    }

    private func repair() -> [String] {
        var out: [String] = []
        out.append("== 写入键盘网络授权（v2.0） ==")
        out.append("before: preflight(主 App)=\(preflightDescription(service))")
        out.append("db: \(tccDBReadSummary().split(separator: "\n").first.map(String.init) ?? "")")

        let fm = FileManager.default
        let groupDir = fm.containerURL(forSecurityApplicationGroupIdentifier: ConfigStore.appGroupID)

        // 1) 先备份 TCC.db
        if let group = groupDir {
            let backup = group.appendingPathComponent("tcc-backup.db")
            try? fm.removeItem(at: backup)
            if (try? fm.copyItem(atPath: tccPath, toPath: backup.path)) != nil {
                out.append("已备份 TCC.db 到共享容器")
            } else {
                out.append("备份失败（可能不可读）")
            }
        } else {
            out.append("共享容器不可用，跳过备份")
        }

        // 2) 直接写 TCC.db：主 App + 键盘扩展两条记录
        var db: OpaquePointer?
        let rc = sqlite3_open_v2(tccPath, &db, SQLITE_OPEN_READWRITE, nil)
        if rc == SQLITE_OK, let handle = db {
            sqlite3_busy_timeout(handle, 3000)
            out.append("open db ok")
            out.append("writing row app: \(upsertRow(db: handle, client: appID))")
            out.append("writing row ext: \(upsertRow(db: handle, client: extID))")
            out.append("readback(app): \(readRow(handle, client: appID))")
            out.append("readback(ext): \(readRow(handle, client: extID))")
            sqlite3_close(handle)
            db = nil
        } else {
            let msg: String
            if let handle = db {
                msg = String(cString: sqlite3_errmsg(handle))
                sqlite3_close(handle)
            } else {
                msg = "db 句柄为空, rc=\(rc)"
            }
            out.append("打开 TCC.db 读写失败：\(msg)")
        }

        // 3) 尝试私有 API（放到 fork 的子进程里调用，即使崩也不会把主 App 带走）
        out.append("api set(app): \(setTCCViaChild(bundleURL: Bundle.main.bundleURL))")
        out.append("api set(ext): \(setTCCViaChild(bundleURL: extBundleURL))")

        // 4) 重启 tccd 让新记录生效
        if let pid = findPid(named: "tccd") {
            let r = kill(pid, SIGTERM)
            out.append("tccd pid=\(pid) SIGTERM ret=\(r) errno=\(errno)")
            if r != 0 {
                let r2 = kill(pid, SIGKILL)
                out.append("tccd SIGKILL ret=\(r2) errno=\(errno)")
            }
            usleep(1_500_000)
        } else {
            out.append("未找到 tccd 进程（可能无权限枚举）")
        }

        out.append("after: preflight(主 App)=\(preflightDescription(service))")
        out.append("提示：请切一次键盘或重启手机后再试；若 preflight 仍非 0，把以上文字发我。")

        // 落盘一份日志，便于闪退后重进排查
        if let group = groupDir {
            let logURL = group.appendingPathComponent("diag-repair.log")
            try? out.joined(separator: "\n").write(to: logURL, atomically: true, encoding: .utf8)
        }
        return out
    }

    /// 在 fork 出的子进程里调用 TCCAccessSetForBundle：
    /// 参数是 (CFString service, CFBundleRef bundle, BOOL access)（与系统设置里的调用一致）。
    /// 子进程若崩溃/被信号杀死，只记录状态，主 App 不受影响。
    private func setTCCViaChild(bundleURL: URL) -> String {
        guard let h = tccHandle(), let sym = dlsym(h, "TCCAccessSetForBundle") else { return "符号缺失" }
        guard let b = CFBundleCreate(kCFAllocatorDefault, bundleURL as CFURL) else { return "CFBundleCreate 失败" }
        defer { CFRelease(b) }
        let svc = service as CFString
        let bptr = Unmanaged.passUnretained(b).toOpaque()

        var fds: [Int32] = [-1, -1]
        guard pipe(&fds) == 0 else { return "pipe 失败" }
        let pid = fork()
        if pid == 0 {
            close(fds[0])
            typealias Fn = @convention(c) (CFString, UnsafeMutableRawPointer?, Bool) -> Int32
            let fn = unsafeBitCast(sym, to: Fn.self)
            let r = fn(svc, bptr, true)
            var v = r
            _ = write(fds[1], &v, 4)
            close(fds[1])
            _exit(0)
        }
        close(fds[1])
        var r: Int32 = -999
        _ = read(fds[0], &r, 4)
        close(fds[0])
        if pid < 0 { return "fork 失败" }
        var st: Int32 = 0
        waitpid(pid, &st, 0)
        let sig = st & 0x7f
        if sig != 0 { return "子进程被信号终止 sig=\(sig)" }
        return "ret=\(r)"
    }

    private func upsertRow(db: OpaquePointer, client: String) -> String {
        // 先尝试 UPDATE
        let update = "UPDATE access SET auth_value=2, auth_reason=4, csreq=NULL, last_modified=CAST(strftime('%s','now') AS INTEGER) WHERE service='\(service)' AND client='\(client)' AND client_type=0;"
        if exec(db, update) {
            if sqlite3_changes(db) > 0 { return "updated" }
        } else {
            return "update 失败：\(String(cString: sqlite3_errmsg(db)))"
        }

        // 没有现成行：优先克隆主 App 的行
        if client != appID && rowExists(db, client: appID) {
            let cols = tableColumns(db)
            guard !cols.isEmpty else { return "读取表结构失败" }
            let colList = cols.map { "\"\($0)\"" }.joined(separator: ",")
            let exprs = cols.map { c -> String in
                if c == "client" { return "'\(client)'" }
                if c == "auth_value" { return "2" }
                if c == "auth_reason" { return "4" }
                if c == "csreq" { return "NULL" }
                if c == "last_modified" { return "CAST(strftime('%s','now') AS INTEGER)" }
                return "\"\(c)\""
            }.joined(separator: ",")
            let sql = "INSERT INTO access (\(colList)) SELECT \(exprs) FROM access WHERE service='\(service)' AND client='\(appID)' AND client_type=0 LIMIT 1;"
            if exec(db, sql) { return "cloned from app row" }
            return "clone 失败：\(String(cString: sqlite3_errmsg(db)))"
        }

        // 没有任何行可克隆：按表结构构造最小插入
        let cols = tableColumns(db)
        guard !cols.isEmpty else { return "读取表结构失败" }
        let now = Int(Date().timeIntervalSince1970)
        var names: [String] = []
        var values: [String] = []
        for c in cols {
            switch c {
            case "service": names.append(c); values.append("'\(service)'")
            case "client": names.append(c); values.append("'\(client)'")
            case "client_type": names.append(c); values.append("0")
            case "auth_value": names.append(c); values.append("2")
            case "auth_reason": names.append(c); values.append("4")
            case "auth_version": names.append(c); values.append("1")
            case "csreq": names.append(c); values.append("NULL")
            case "policy_id": names.append(c); values.append("NULL")
            case "indirect_object_identifier_type": names.append(c); values.append("0")
            case "indirect_object_identifier": names.append(c); values.append("'UNUSED'")
            case "indirect_object_code_identity": names.append(c); values.append("NULL")
            case "flags": names.append(c); values.append("0")
            case "last_modified": names.append(c); values.append("\(now)")
            case "pid": names.append(c); values.append("NULL")
            case "pid_version": names.append(c); values.append("NULL")
            case "boot_uuid": names.append(c); values.append("'UNUSED'")
            case "last_reminded": names.append(c); values.append("0")
            default: break
            }
        }
        let sql = "INSERT INTO access (\(names.map { "\"\($0)\"" }.joined(separator: ","))) VALUES (\(values.joined(separator: ",")));"
        if exec(db, sql) { return "inserted" }
        return "insert 失败：\(String(cString: sqlite3_errmsg(db)))"
    }

    private func tableColumns(_ db: OpaquePointer) -> [String] {
        var cols: [String] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "PRAGMA table_info(access);", -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let c = sqlite3_column_text(stmt, 1) { cols.append(String(cString: c)) }
            }
        }
        if let stmt { sqlite3_finalize(stmt) }
        return cols
    }

    private func rowExists(_ db: OpaquePointer, client: String) -> Bool {
        var stmt: OpaquePointer?
        var found = false
        let sql = "SELECT 1 FROM access WHERE service='\(service)' AND client='\(client)' AND client_type=0 LIMIT 1;"
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            found = sqlite3_step(stmt) == SQLITE_ROW
        }
        if let stmt { sqlite3_finalize(stmt) }
        return found
    }

    private func readRow(_ db: OpaquePointer, client: String) -> String {
        var stmt: OpaquePointer?
        var result = "无记录"
        let sql = "SELECT auth_value, auth_reason, length(csreq), last_modified FROM access WHERE service='\(service)' AND client='\(client)' AND client_type=0 LIMIT 1;"
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, sqlite3_step(stmt) == SQLITE_ROW {
            func col(_ i: Int32) -> String {
                guard let c = sqlite3_column_text(stmt, i) else { return "NULL" }
                return String(cString: c)
            }
            result = "auth=\(col(0)) reason=\(col(1)) csreqLen=\(col(2)) last=\(col(3))"
        }
        if let stmt { sqlite3_finalize(stmt) }
        return result
    }

    private func exec(_ db: OpaquePointer, _ sql: String) -> Bool {
        sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
    }

    private func findPid(named name: String) -> pid_t? {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count)
        guard sysctl(&mib, 3, &procs, &size, nil, 0) == 0 else { return nil }
        let actual = size / MemoryLayout<kinfo_proc>.stride
        for p in procs.prefix(actual) {
            let comm = withUnsafeBytes(of: p.kp_proc.p_comm) { raw -> String in
                let bytes = raw.prefix(16).prefix { $0 != 0 }
                return String(decoding: bytes, as: UTF8.self)
            }
            if comm == name { return p.kp_proc.p_pid }
        }
        return nil
    }

    // MARK: - TCC 私有 API 读取

    private func tccHandle() -> UnsafeMutableRawPointer? {
        dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_NOW)
    }

    private func preflightDescription(_ service: String) -> String {
        guard let h = tccHandle(), let sym = dlsym(h, "TCCAccessPreflight") else { return "符号缺失" }
        typealias Fn = @convention(c) (CFString, UnsafeRawPointer?) -> Int32
        let fn = unsafeBitCast(sym, to: Fn.self)
        let r = fn(service as CFString, nil)
        let text: String
        switch r {
        case 0: text = "已授权(0)"
        case 1: text = "拒绝/未授权(1)"
        case 2: text = "未决定(2)"
        default: text = "未知(\(r))"
        }
        return "\(text) raw=\(r)"
    }

    private func tccInfoForBundle(bundleURL: URL) -> String {
        guard let h = tccHandle(), let sym = dlsym(h, "TCCAccessCopyInformationForBundle") else { return "符号缺失" }
        typealias Fn = @convention(c) (UnsafeRawPointer?) -> Unmanaged<CFArray>?
        let fn = unsafeBitCast(sym, to: Fn.self)
        guard let b = CFBundleCreate(kCFAllocatorDefault, bundleURL as CFURL) else { return "CFBundleCreate 失败" }
        defer { CFRelease(b) }
        guard let arr = fn(Unmanaged.passUnretained(b).toOpaque()) else { return "nil" }
        let value = arr.takeRetainedValue()
        let s = String(describing: value)
        return String(s.prefix(800))
    }

    private var extBundleURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("PlugIns/KeyboardExtension.appex")
    }

    // MARK: - 其它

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
