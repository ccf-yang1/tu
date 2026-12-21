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

    /// 最近一次 readText 是否可能不完整：
    /// iOS「允许粘贴」授权首次读取可能只返回第一个 pasteboard item（或只返回第一条），
    /// 通过 numberOfItems 与实际拿到文本的 item 数对比检测。
    private(set) var lastReadMayBeIncomplete = false

    private struct Collected {
        var pieces: [String]
        var textItemCount: Int
        var expectedItems: Int
    }

    private func collectText() -> Collected {
        let pasteboard = UIPasteboard.general
        let expected = max(1, pasteboard.numberOfItems)
        let items = pasteboard.items
        let textKeys = ["public.utf8-plain-text", "public.plain-text", "public.text", "NSStringPboardType"]

        var pieces: [String] = []
        var textItemCount = 0
        for item in items {
            var text: String?
            for key in textKeys {
                if let value = item[key] as? String {
                    text = value
                    break
                }
            }
            if text == nil {
                text = item.values.compactMap { $0 as? String }.first
            }
            if text == nil {
                if let data = item.values.compactMap({ $0 as? Data }).first {
                    text = String(data: data, encoding: .utf8)
                }
            }
            guard let raw = text else { continue }
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            textItemCount += 1
            guard pieces.last != trimmed else { continue }
            pieces.append(trimmed)
        }
        if pieces.isEmpty, let single = pasteboard.string {
            let trimmed = single.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                pieces.append(trimmed)
                textItemCount = max(textItemCount, 1)
            }
        }
        return Collected(pieces: pieces, textItemCount: textItemCount, expectedItems: expected)
    }

    /// 仅在用户点胶囊 / 开启自动读取时调用。
    /// 注意：微信等 App 复制多条消息时可能写入多个 pasteboard item（每条一个），
    /// 只取 `UIPasteboard.general.string` 会仅得到第一个 item（第一条消息）；
    /// 这里遍历全部 item 取文本并按空行拼接，避免空行 / 多 item 复制丢内容。
    func readText() -> String? {
        var result = collectText()
        var mayBeIncomplete = result.expectedItems > 1 && result.textItemCount < result.expectedItems

        // 授权确认后首次 items 可能只给了第一个：已授权状态下立即再读一次补全
        if mayBeIncomplete {
            let retry = collectText()
            if retry.pieces.count > result.pieces.count || retry.textItemCount > result.textItemCount {
                result = retry
            }
            mayBeIncomplete = result.expectedItems > 1 && result.textItemCount < result.expectedItems
        }
        lastReadMayBeIncomplete = mayBeIncomplete
        guard !result.pieces.isEmpty else { return nil }
        return result.pieces.joined(separator: "\n\n")
    }
}

/// 微信「选择到这里」复制出来通常是多条消息拼接：消息之间用空行分隔，单条消息内部可能有「昵称 / 时间 / 正文」多行。
/// 按空行分块保留每条消息的完整多行结构，不因空行或逐行拆分丢失后面的内容。
enum ClipboardSplitter {
    static func messages(from raw: String, limit: Int = 6) -> [String] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var blocks: [String] = []
        var current: [String] = []
        func flush() {
            let text = current
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, blocks.last != text {
                blocks.append(text)
            }
            current.removeAll()
        }

        for line in normalized.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                flush()
            } else {
                current.append(trimmed)
            }
        }
        flush()

        let cap = max(1, limit)
        guard blocks.count > cap else { return blocks }
        // 超出条数上限时不丢正文：前面多块合并成一条，保留最近 cap-1 条
        let head = blocks.prefix(blocks.count - cap + 1).joined(separator: "\n\n")
        return [head] + blocks.suffix(cap - 1)
    }
}
