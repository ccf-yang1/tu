import UIKit

/// 输入框全文读写工具：`documentContextBeforeInput` 在部分宿主里只返回光标附近的一小段窗口（约二三十字），
/// 直接用它读取 / 替换会丢掉前半段；这里通过分段移动光标把全文凑齐，再把光标恢复到原位。
enum TextDocumentReader {
    private static let maxSteps = 120
    private static let maxChars = 4000

    /// 读取光标前的全部文本（不受单次上下文窗口限制），读取后光标回到原位置
    static func fullTextBeforeCursor(_ proxy: UITextDocumentProxy, maxChars: Int = maxChars) -> String {
        guard let first = proxy.documentContextBeforeInput, !first.isEmpty else { return "" }
        var collected = first
        var window = first
        var lastAfter = proxy.documentContextAfterInput ?? ""
        var movedSteps = 0
        var movedUnits = 0

        while movedSteps < maxSteps, collected.utf16.count < maxChars {
            let step = max(1, window.utf16.count)
            proxy.adjustTextPosition(byCharacterOffset: -step)
            let nextBefore = proxy.documentContextBeforeInput ?? ""
            let nextAfter = proxy.documentContextAfterInput ?? ""

            if nextBefore.isEmpty {
                movedUnits += step
                movedSteps += 1
                break
            }
            // 宿主不响应光标移动：避免死循环，按当前已读内容返回
            if nextBefore == window && nextAfter == lastAfter {
                break
            }
            collected = nextBefore + collected
            window = nextBefore
            lastAfter = nextAfter
            movedUnits += step
            movedSteps += 1
        }

        if movedSteps > 0, movedUnits > 0 {
            proxy.adjustTextPosition(byCharacterOffset: movedUnits)
        }
        return collected
    }

    /// 把光标移动到输入框末尾（用于清空输入框前先到达末尾）
    static func moveCursorToEnd(_ proxy: UITextDocumentProxy) {
        var steps = 0
        while steps < maxSteps {
            let after = proxy.documentContextAfterInput ?? ""
            if after.isEmpty { break }
            proxy.adjustTextPosition(byCharacterOffset: after.utf16.count)
            steps += 1
        }
    }
}

struct Writeback: Equatable {
    /// 本次从输入框删掉的字符数（选区长度 / 草稿被替换掉的后缀长度）
    let deletedCount: Int
    /// 本次真正写入输入框的文本（公共前缀裁剪后的后缀 / 整段插入）
    let inserted: String
    /// 被替换或被选中原文（用于撤销时还原后缀）
    let before: String
    /// 最终呈现给用户的完整结果（用于日志 / 调试）
    let after: String
    let replacedDraft: Bool
}

/// 写回输入框：选区优先；帮我改 / 翻译替换草稿，帮我回插入光标处；支持多次撤销。
final class TextWriter {
    private(set) var undoStack: [Writeback] = []

    /// - Parameters:
    ///   - replaceDraft: true = 替换选区或光标前草稿（帮我改 / 翻译）；false = 光标处插入（帮我回）
    /// 说明：草稿始终按完整内容处理，不截取末尾。
    func apply(
        _ text: String,
        replaceDraft: Bool,
        proxy: UITextDocumentProxy
    ) -> Writeback? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1) 选区优先：只替换选中的那一段，其余不动
        if let selection = proxy.selectedText, !selection.isEmpty {
            for _ in 0..<selection.count {
                proxy.deleteBackward()
            }
            proxy.insertText(trimmed)
            let wb = Writeback(
                deletedCount: selection.count,
                inserted: trimmed,
                before: selection,
                after: trimmed,
                replacedDraft: true
            )
            push(wb)
            return wb
        }

        // 2) 替换光标前全部草稿（不截断，输入框里有多少字就处理多少字）
        //    注意：documentContextBeforeInput 在部分宿主里只有近处窗口，需分段凑齐全文
        let draft = TextDocumentReader.fullTextBeforeCursor(proxy)
        if replaceDraft, !draft.isEmpty {
            let oldChars = Array(draft)
            let newChars = Array(trimmed)
            var prefix = 0
            while prefix < oldChars.count && prefix < newChars.count && oldChars[prefix] == newChars[prefix] {
                prefix += 1
            }
            let deleted = oldChars.count - prefix
            if deleted > 0 {
                for _ in 0..<deleted {
                    proxy.deleteBackward()
                }
            }
            let inserted = String(newChars[prefix...])
            if !inserted.isEmpty {
                proxy.insertText(inserted)
            }
            let wb = Writeback(
                deletedCount: deleted,
                inserted: inserted,
                before: draft,
                after: trimmed,
                replacedDraft: true
            )
            push(wb)
            return wb
        }

        // 3) 纯插入
        proxy.insertText(trimmed)
        let wb = Writeback(
            deletedCount: 0,
            inserted: trimmed,
            before: "",
            after: trimmed,
            replacedDraft: false
        )
        push(wb)
        return wb
    }

    /// 撤销最近一次写入：删掉真正写进去的那段，再把当时删掉的后缀补回去
    @discardableResult
    func undo(proxy: UITextDocumentProxy) -> Bool {
        guard let wb = undoStack.popLast() else { return false }
        for _ in 0..<wb.inserted.count {
            proxy.deleteBackward()
        }
        if wb.deletedCount > 0, !wb.before.isEmpty {
            let restoreCount = min(wb.deletedCount, wb.before.count)
            let restore = String(wb.before.suffix(restoreCount))
            if !restore.isEmpty {
                proxy.insertText(restore)
            }
        }
        return true
    }

    func clearUndo() {
        undoStack.removeAll()
    }

    private func push(_ wb: Writeback) {
        undoStack.append(wb)
        if undoStack.count > 3 {
            undoStack.removeFirst(undoStack.count - 3)
        }
    }
}
