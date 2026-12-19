import UIKit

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
    func apply(
        _ text: String,
        replaceDraft: Bool,
        proxy: UITextDocumentProxy,
        maxChars: Int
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

        // 2) 替换光标前草稿（超出上限时只处理末尾 maxChars 字）
        let draft = proxy.documentContextBeforeInput ?? ""
        if replaceDraft, !draft.isEmpty {
            let capped = draft.count > maxChars ? String(draft.suffix(maxChars)) : draft
            let oldChars = Array(capped)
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
                before: capped,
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
