import Foundation
import UIKit

// MARK: - 错误

enum VaultError: LocalizedError, Equatable {
    case emptyPassword
    case weakPassword(String)
    case passwordMismatch
    case patternTooShort
    case patternInvalid
    case kdfFailed
    case cryptoFailed
    case corrupted
    case authenticationFailed
    case vaultNotCreated
    case vaultAlreadyExists
    case locked
    case notFound
    case storageFull(String)
    case ioFailed(String)
    case backupInvalid(String)

    var errorDescription: String? {
        switch self {
        case .emptyPassword:            return "密码不能为空"
        case .weakPassword(let m):      return m
        case .passwordMismatch:         return "两次输入的密码不一致"
        case .patternTooShort:          return "至少连接 4 个点"
        case .patternInvalid:           return "图案无效"
        case .kdfFailed:                return "密钥派生失败，请重试"
        case .cryptoFailed:             return "加密失败"
        case .corrupted:                return "数据已损坏"
        case .authenticationFailed:     return "密码或图案错误"
        case .vaultNotCreated:          return "保险库尚未创建"
        case .vaultAlreadyExists:       return "保险库已存在"
        case .locked:                   return "保险库已锁定"
        case .notFound:                 return "内容不存在"
        case .storageFull(let m):       return "存储空间不足：\(m)"
        case .ioFailed(let m):          return "读写失败：\(m)"
        case .backupInvalid(let m):     return "备份文件无法读取：\(m)"
        }
    }
}

// MARK: - 密码策略

enum PasswordPolicy {
    /// 与需求文档一致：10 位起。自用场景下这是安全与易用的平衡点。
    static let minLength = 10

    static func validate(_ raw: String) -> VaultError? {
        if raw.isEmpty { return .emptyPassword }
        // 用 grapheme cluster 计数，中文口令按字算
        if raw.count < minLength {
            return .weakPassword("至少 \(minLength) 位，建议用 4~5 个不相关的词组成口令句")
        }
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .weakPassword("不能只有空格")
        }
        return nil
    }

    /// 粗略强度，仅用于界面提示，不参与任何安全判断。
    static func strength(_ raw: String) -> (score: Int, label: String) {
        var s = 0
        if raw.count >= 10 { s += 1 }
        if raw.count >= 14 { s += 1 }
        if raw.count >= 18 { s += 1 }
        if raw.rangeOfCharacter(from: .decimalDigits) != nil { s += 1 }
        if raw.rangeOfCharacter(from: .letters) != nil { s += 1 }
        if raw.rangeOfCharacter(from: CharacterSet(charactersIn: " .,-_@#!$%^&*")) != nil { s += 1 }
        s = min(s, 5)
        let labels = ["很弱", "弱", "一般", "较强", "强", "很强"]
        return (s, labels[s])
    }

    /// 密码进入 KDF 前统一做 NFC 规范化。
    /// 否则同一个中文密码用不同输入法可能产生不同码位，导致"密码对却打不开"。
    static func normalized(_ raw: String) -> Data {
        Data(raw.precomposedStringWithCanonicalMapping.utf8)
    }
}

// MARK: - 图案锁

/// 3×3 图案。索引按行优先：0 1 2 / 3 4 5 / 6 7 8
///
/// 安全说明：图案的熵极低（4 点图案的理论上限只有 3024 种，实际有效约 1624 种）。
/// 因此图案槽额外绑定一枚只存在于本机 Keychain 的随机密钥，
/// 使得攻击者即使拿到整个保险库文件，也无法离线枚举图案。
enum PatternCode {
    static let minPoints = 4
    static let maxPoints = 9

    /// 校验图案合法性：不重复、长度合规、"跨点必须经过已选点"由 UI 层保证（系统交互已强制）。
    static func validate(_ points: [Int]) -> VaultError? {
        guard points.count >= minPoints else { return .patternTooShort }
        guard points.count <= maxPoints else { return .patternInvalid }
        guard points.allSatisfy({ (0...8).contains($0) }) else { return .patternInvalid }
        guard Set(points).count == points.count else { return .patternInvalid }
        return nil
    }

    /// 序列化成 KDF 输入字节。带固定域前缀，避免与密码输入混淆。
    static func material(_ points: [Int]) -> Data {
        let joined = points.map(String.init).joined(separator: ",")
        return Data("PVLT-PATTERN-V1|\(joined)".utf8)
    }

    /// 用于界面展示的字符串，例如 "1-5-9-6"
    static func describe(_ points: [Int]) -> String {
        points.map { String($0 + 1) }.joined(separator: "-")
    }
}

// MARK: - 尝试节流

/// 连续失败后的递增等待。目的不是防住有备而来的攻击者（那要靠 KDF），
/// 而是防住"手机被别人拿到后随手乱试"。
final class LockoutGate {
    private let defaults = UserDefaults.standard
    private let failKey = "pv.lock.fails"
    private let untilKey = "pv.lock.until"

    /// 第 n 次失败后的等待秒数；超出数组长度则取最后一项。
    private let ladder: [TimeInterval] = [0, 0, 3, 8, 20, 60, 180, 600]

    var failureCount: Int {
        defaults.integer(forKey: failKey)
    }

    var isLocked: Bool {
        remaining() > 0
    }

    func remaining() -> TimeInterval {
        let until = defaults.double(forKey: untilKey)
        guard until > 0 else { return 0 }
        return max(0, until - Date().timeIntervalSince1970)
    }

    func registerFailure() {
        let n = failureCount + 1
        defaults.set(n, forKey: failKey)
        let idx = min(n, ladder.count - 1)
        let wait = ladder[idx]
        if wait > 0 {
            defaults.set(Date().timeIntervalSince1970 + wait, forKey: untilKey)
        }
    }

    func reset() {
        defaults.removeObject(forKey: failKey)
        defaults.removeObject(forKey: untilKey)
    }

    var hint: String? {
        guard isLocked else { return nil }
        let s = Int(remaining().rounded(.up))
        return s > 60 ? "请 \(s / 60) 分 \(s % 60) 秒后重试" : "请 \(s) 秒后重试"
    }
}

// MARK: - 本地设置

enum AppSettings {
    private static let d = UserDefaults.standard

    /// 切后台多久后重新上锁。0 表示立即。
    static var autoLockSeconds: Int {
        get { d.object(forKey: "pv.autolock") as? Int ?? 30 }
        set { d.set(newValue, forKey: "pv.autolock") }
    }

    /// 解锁方式偏好：密码 / 图案（仅决定默认展示哪个，两者都可用）
    static var preferredUnlock: UnlockMethod {
        get { UnlockMethod(rawValue: d.string(forKey: "pv.unlock.method") ?? "") ?? .password }
        set { d.set(newValue.rawValue, forKey: "pv.unlock.method") }
    }

    static var lastBackupAt: Date? {
        get {
            let t = d.double(forKey: "pv.backup.last")
            return t > 0 ? Date(timeIntervalSince1970: t) : nil
        }
        set {
            if let v = newValue { d.set(v.timeIntervalSince1970, forKey: "pv.backup.last") }
            else { d.removeObject(forKey: "pv.backup.last") }
        }
    }

    static var lastBackupBytes: Int64 {
        get { Int64(d.double(forKey: "pv.backup.bytes")) }
        set { d.set(Double(newValue), forKey: "pv.backup.bytes") }
    }

    /// 已跳过清理提醒的批次 id
    static var snoozedBatches: Set<String> {
        get { Set(d.stringArray(forKey: "pv.cleanup.snooze") ?? []) }
        set { d.set(Array(newValue), forKey: "pv.cleanup.snooze") }
    }
}

enum UnlockMethod: String, CaseIterable {
    case password
    case pattern

    var title: String {
        switch self {
        case .password: return "密码"
        case .pattern: return "图案"
        }
    }
}

// MARK: - 格式化

enum Fmt {
    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useKB, .useMB, .useGB]
        return f
    }()

    static func bytes(_ n: Int64) -> String {
        n <= 0 ? "0 MB" : byteFormatter.string(fromByteCount: n)
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func day(_ d: Date) -> String { dayFormatter.string(from: d) }

    private static let dayTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    static func dayTime(_ d: Date) -> String { dayTimeFormatter.string(from: d) }

    private static let relFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.unitsStyle = .short
        return f
    }()

    static func relative(_ d: Date) -> String {
        relFormatter.localizedString(for: d, relativeTo: Date())
    }

    static func duration(_ s: Double) -> String {
        if s < 1 { return "不到 1 秒" }
        if s < 60 { return "\(Int(s.rounded())) 秒" }
        let m = Int(s) / 60, sec = Int(s) % 60
        return sec == 0 ? "\(m) 分钟" : "\(m) 分 \(sec) 秒"
    }
}

// MARK: - 小工具

extension Data {
    var hexShort: String {
        prefix(4).map { String(format: "%02x", $0) }.joined()
    }
}

extension FileManager {
    /// 沙盒内所有需要"不进备份"的目录统一设置一次。
    func markExcludedFromBackup(_ url: URL) {
        var u = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? u.setResourceValues(values)
    }

    func directorySize(_ url: URL) -> Int64 {
        guard let e = enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        var total: Int64 = 0
        for case let f as URL in e {
            let v = try? f.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if v?.isRegularFile == true { total += Int64(v?.fileSize ?? 0) }
        }
        return total
    }
}

/// 磁盘余量预检：导入前要保证写得下，且留 10% 余量。
enum DiskSpace {
    static func freeBytes() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return Int64(v?.volumeAvailableCapacityForImportantUsage ?? 0)
    }

    static func ensure(needed: Int64) throws {
        let free = freeBytes()
        let reserve = Int64(Double(needed) * 0.1)
        if free < needed + reserve {
            throw VaultError.storageFull("需要 \(Fmt.bytes(needed))，可用 \(Fmt.bytes(free))")
        }
    }
}
