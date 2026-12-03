import SwiftUI
import PhotosUI
import UIKit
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
    /// 一次选择的结果：成功落地的副本 + 失败张数。
    /// 失败不再让整批报废：能读几张就导入几张。
    struct Outcome {
        var sources: [ImportSource]
        var failed: Int
        var total: Int { sources.count + failed }
    }

    /// 单张的最长等待。iCloud 原图没下载完时，系统回调可能永远不来，
    /// 必须自己兜底，否则整次导入会卡死在「准备中」。
    private static let itemTimeout: TimeInterval = 25
    /// 同时最多向系统要几张。iCloud 下载是网络等待，串行会慢很多倍。
    private static let concurrency = 4

    /// 系统给的临时文件地址在回调返回后即失效，必须当场复制到自己的 tmp。
    /// 复制件会在加密入库后立刻删除。
    static func collect(_ results: [PHPickerResult]) async -> Outcome {
        guard !results.isEmpty else { return Outcome(sources: [], failed: 0) }

        var slots = [ImportSource?](repeating: nil, count: results.count)

        await withTaskGroup(of: (Int, ImportSource?).self) { group in
            var next = 0
            let seed = min(concurrency, results.count)
            while next < seed {
                let index = next
                let result = results[index]
                group.addTask { (index, await copyOne(result)) }
                next += 1
            }

            while let (index, source) = await group.next() {
                slots[index] = source
                if next < results.count {
                    let index = next
                    let result = results[index]
                    group.addTask { (index, await copyOne(result)) }
                    next += 1
                }
            }
        }

        let sources = slots.compactMap { $0 }
        return Outcome(sources: sources, failed: results.count - sources.count)
    }

    // MARK: 单张

    /// 三条路依次尝试：
    /// 1. 文件表示 —— 保留原始编码（HEIC 不被转码），最快也最省内存；
    /// 2. 数据表示 —— 部分 iCloud / 经过编辑的照片没有文件表示；
    /// 3. 让系统解码成 UIImage 再存 JPEG —— 截图、贴纸、部分第三方 App 生成的图只支持这条。
    private static func copyOne(_ result: PHPickerResult) async -> ImportSource? {
        let provider = result.itemProvider
        let types = candidateTypes(provider)
        guard !types.isEmpty else { return nil }

        for type in types {
            if let source = await loadFile(provider, type: type) { return source }
        }
        for type in types {
            if let source = await loadData(provider, type: type) { return source }
        }
        return await loadDecoded(provider)
    }

    /// 只认「本身就是图片」的已注册类型。
    /// 直接传 public.image 给 loadFileRepresentation 在真机上经常失败——
    /// 系统的 provider 对抽象类型不保证支持，但对具体类型（public.heic 等）支持。
    private static func candidateTypes(_ provider: NSItemProvider) -> [String] {
        var seen = Set<String>()
        var types: [String] = []
        for id in provider.registeredTypeIdentifiers {
            guard let ut = UTType(id), ut.conforms(to: .image) else { continue }
            guard seen.insert(id).inserted else { continue }
            types.append(id)
        }
        if types.isEmpty && provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            types = [UTType.image.identifier]
        }
        return types
    }

    private static func loadFile(_ provider: NSItemProvider, type: String) async -> ImportSource? {
        await withDeadline { finish in
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                guard let url else {
                    finish(nil)
                    return
                }
                finish(stage(url))
            }
        }
    }

    private static func loadData(_ provider: NSItemProvider, type: String) async -> ImportSource? {
        await withDeadline { finish in
            provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
                guard let data, !data.isEmpty else {
                    finish(nil)
                    return
                }
                let ext = UTType(type)?.preferredFilenameExtension ?? "jpg"
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent("pv-import-\(UUID().uuidString).\(ext)")
                do {
                    try data.write(to: dst, options: .atomic)
                    finish(ImportSource(url: dst, name: "image.\(ext)"))
                } catch {
                    finish(nil)
                }
            }
        }
    }

    private static func loadDecoded(_ provider: NSItemProvider) async -> ImportSource? {
        await withDeadline { finish in
            provider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage,
                      let data = flatten(image).jpegData(compressionQuality: 0.94) else {
                    finish(nil)
                    return
                }
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent("pv-import-\(UUID().uuidString).jpg")
                do {
                    try data.write(to: dst, options: .atomic)
                    finish(ImportSource(url: dst, name: "image.jpg"))
                } catch {
                    finish(nil)
                }
            }
        }
    }

    /// 把 EXIF 方向烘焙进像素，避免转成 JPEG 后方向丢失
    private static func flatten(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func stage(_ url: URL) -> ImportSource? {
        let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent("pv-import-\(UUID().uuidString).\(ext)")
        do {
            try FileManager.default.copyItem(at: url, to: dst)
            return ImportSource(url: dst, name: url.lastPathComponent)
        } catch {
            return nil
        }
    }

    // MARK: 超时

    /// 保证 continuation 只被 resume 一次，并且超时后立即返回，不等系统回调。
    private static func withDeadline(_ work: (@escaping (ImportSource?) -> Void) -> Void) async -> ImportSource? {
        await withCheckedContinuation { (continuation: CheckedContinuation<ImportSource?, Never>) in
            let once = ResumeOnce(continuation)
            let timer = DispatchWorkItem { once.finish(nil) }
            DispatchQueue.global(qos: .userInitiated)
                .asyncAfter(deadline: .now() + itemTimeout, execute: timer)
            work { source in
                timer.cancel()
                once.finish(source)
            }
        }
    }

    private final class ResumeOnce {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<ImportSource?, Never>?

        init(_ continuation: CheckedContinuation<ImportSource?, Never>) {
            self.continuation = continuation
        }

        func finish(_ value: ImportSource?) {
            lock.lock()
            let c = continuation
            continuation = nil
            lock.unlock()
            c?.resume(returning: value)
        }
    }
}
