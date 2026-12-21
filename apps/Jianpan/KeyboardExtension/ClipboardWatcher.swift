import UIKit

/// 剪贴板感知：只轮询 changeCount（整数计数，不涉隐私、不弹系统粘贴确认），
/// 计数变了只通知「有新内容」；真正读 string 只在用户点「读取」胶囊（或开启自动读取）时。
final class ClipboardWatcher {
    /// 进程内记住上次看到的计数（nil = 进程内第一次启动），用于判断「键盘隐藏期间是否复制过新内容」
    private static var lastChangeCount: Int?

    var onChanged: (() -> Void)?

    private var timer: Timer?
    private var lastCount: Int = UIPasteboard.general.changeCount

    func start() {
        stop()
        let current = UIPasteboard.general.changeCount
        lastCount = current
        let changedWhileHidden = ClipboardWatcher.lastChangeCount != current
        ClipboardWatcher.lastChangeCount = current
        if changedWhileHidden {
            DispatchQueue.main.async { [weak self] in
                self?.onChanged?()
            }
        }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            let current = UIPasteboard.general.changeCount
            guard current != self.lastCount else { return }
            self.lastCount = current
            ClipboardWatcher.lastChangeCount = current
            self.onChanged?()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 仅在用户点胶囊 / 开启自动读取时调用
    func readText() -> String? {
        UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 微信「选择到这里」复制出来通常是多行拼接：按换行拆开，过滤空行与时间戳行，去重。
enum ClipboardSplitter {
    static func messages(from raw: String, limit: Int = 6) -> [String] {
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .filter { line in
                line.range(
                    of: "^([昨今前]天|\\d{1,2}[:：]\\d{2}|\\d{4}[-/]\\d{1,2}[-/]\\d{1,2}).*$",
                    options: .regularExpression
                ) == nil
            }
        let unique = lines.reduce(into: [String]()) { acc, line in
            if acc.last != line { acc.append(line) }
        }
        let cap = max(1, limit)
        guard unique.count > cap else { return unique }
        // 超出条数上限时不丢正文：前面多行合并成一条，保留最近 cap-1 条
        let head = unique.prefix(unique.count - cap + 1).joined(separator: "\n")
        return [head] + unique.suffix(cap - 1)
    }
}
