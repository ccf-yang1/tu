import Foundation
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// 用 ImageIO 直接出缩略图，避免整张大图解码进内存。
/// 缩略图同样是密文落盘 —— 不允许出现"原图加密、缩略图明文"的漏洞。
enum Thumbnailer {
    struct Output {
        let jpeg: Data
        let pixelWidth: Int
        let pixelHeight: Int
    }

    /// - Parameter maxPixel: 长边上限。480 足够 3 列网格与全屏预览的清晰度。
    static func make(from url: URL, maxPixel: Int = 480, quality: CGFloat = 0.72) throws -> Output {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            throw VaultError.ioFailed("无法识别图片格式")
        }

        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let w = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let h = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0

        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // 按 EXIF 方向摆正
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
            throw VaultError.ioFailed("无法生成缩略图")
        }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw VaultError.ioFailed("无法编码缩略图")
        }
        CGImageDestinationAddImage(dest, thumb, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw VaultError.ioFailed("缩略图编码失败")
        }

        return Output(jpeg: out as Data,
                      pixelWidth: w > 0 ? w : thumb.width,
                      pixelHeight: h > 0 ? h : thumb.height)
    }

    static func image(from data: Data) -> UIImage? {
        UIImage(data: data)
    }
}
