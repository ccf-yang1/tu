import Foundation

enum Fmt {
    static func bytes(_ count: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        return formatter.string(fromByteCount: Int64(count))
    }

    static func relative(_ date: Date?) -> String {
        guard let date else { return "—" }
        let interval = Date().timeIntervalSince(date)
        if interval < 60 { return "刚刚" }
        if interval < 3600 { return "\(Int(interval / 60)) 分钟前" }
        if interval < 86_400 { return "\(Int(interval / 3600)) 小时前" }
        if interval < 86_400 * 30 { return "\(Int(interval / 86_400)) 天前" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func day(_ date: Date?) -> String {
        guard let date else { return "—" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// 仓库名合法性：字母数字点横线下划线，不能以点开头结尾
    static func repoNameIssue(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return "仓库名不能为空" }
        if trimmed.contains(" ") { return "不能有空格，提交时会把空格换成连字符" }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        if trimmed.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            return "只能用字母、数字、点、横线和下划线"
        }
        if trimmed.hasPrefix(".") || trimmed.hasSuffix(".") { return "不能以点开头或结尾" }
        if trimmed.count > 100 { return "名字太长了" }
        return nil
    }

    static func normalizedRepoName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "-")
            .lowercased()
    }

    static func isImage(path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        return ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "tiff"].contains(ext)
    }

    static func isText(path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        let known = ["md", "markdown", "txt", "json", "yml", "yaml", "swift", "py", "js", "ts",
                     "tsx", "jsx", "html", "htm", "css", "scss", "sh", "bash", "zsh", "c", "h",
                     "cpp", "hpp", "m", "mm", "go", "rs", "java", "kt", "rb", "php", "sql",
                     "toml", "ini", "xml", "plist", "csv", "gitignore", "lock", "conf", "env"]
        if known.contains(ext) { return true }
        if ext.isEmpty { return true }
        return false
    }

    static func sizeLimitExceeded(_ size: Int) -> Bool {
        size > 100 * 1024 * 1024
    }
}
