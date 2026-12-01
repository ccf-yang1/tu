import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 系统照片选择器

/// 用 PHPickerViewController：进程外选图，App 全程不申请相册权限。
struct PhotoPickerView: UIViewControllerRepresentable {
    let onPicked: ([PHPickerResult]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 0                    // 0 = 不限
        config.preferredAssetRepresentationMode = .current
        let vc = PHPickerViewController(configuration: config)
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPicked: onPicked) }

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onPicked: ([PHPickerResult]) -> Void
        init(onPicked: @escaping ([PHPickerResult]) -> Void) { self.onPicked = onPicked }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            onPicked(results)
        }
    }
}

// MARK: - 把选择结果落成本地临时文件

enum PhotoImporter {
    /// 系统给的临时文件地址在回调返回后即失效，必须当场复制到自己的 tmp。
    /// 复制件会在加密入库后立刻删除。
    static func collect(_ results: [PHPickerResult]) async -> [ImportSource] {
        var out: [ImportSource] = []
        for r in results {
            if let s = await copyOne(r) { out.append(s) }
        }
        return out
    }

    private static func copyOne(_ result: PHPickerResult) async -> ImportSource? {
        let provider = result.itemProvider
        guard provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) else { return nil }

        return await withCheckedContinuation { (cont: CheckedContinuation<ImportSource?, Never>) in
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                guard let url else {
                    cont.resume(returning: nil)
                    return
                }
                let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent("pv-import-\(UUID().uuidString).\(ext)")
                do {
                    try FileManager.default.copyItem(at: url, to: dst)
                    cont.resume(returning: ImportSource(url: dst, name: url.lastPathComponent))
                } catch {
                    cont.resume(returning: nil)
                }
            }
        }
    }
}
