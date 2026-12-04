import Foundation

/// 数值格式化。规则与网页版逐条对齐，保证同一组参数在两边的显示一致。
enum Fmt {

    static func k(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        if v >= 1e9 { return String(format: "%.2fB", v / 1e9) }
        if v >= 1e6 { return String(format: "%.2fM", v / 1e6) }
        if v >= 1e3 { return String(format: "%.1fK", v / 1e3) }
        return String(format: "%.0f", v)
    }

    static func ms(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        if v >= 1000 { return String(format: "%.2fs", v / 1000) }
        return String(format: "%.1fms", v)
    }

    static func num(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        return v >= 100 ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }

    static func gb(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        return String(format: "%.1f GB", v)
    }

    static func pct(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        return String(format: "%.1f%%", v * 100)
    }

    static func bytes(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        if v >= 1_073_741_824 { return String(format: "%.2f GB", v / 1_073_741_824) }
        if v >= 1_048_576 { return String(format: "%.1f MB", v / 1_048_576) }
        if v >= 1024 { return String(format: "%.1f KB", v / 1024) }
        return String(format: "%.0f B", v)
    }

    /// 带千分位的整数，用于 token 数这类大整数。
    static func grouped(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.0f", v)
    }

    static func tokens(_ v: Double) -> String {
        v >= 1e4 ? k(v) : String(format: "%.0f", v)
    }
}
