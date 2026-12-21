import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

nonisolated enum ImageUtil {
    /// Сохраняет уменьшенную копию картинки в JPEG.
    static func writeThumbnail(_ data: Data, to url: URL, maxPixel: Int = 900) -> Bool {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary),
              let dst = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(dst, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(dst)
    }

    static func load(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }
}

/// Кэш обложек в памяти.
actor CoverCache {
    static let shared = CoverCache()
    private var cache: [String: CGImage] = [:]

    func image(named name: String?, in directory: URL) -> CGImage? {
        guard let name else { return nil }
        if let cached = cache[name] { return cached }
        let image = ImageUtil.load(directory.appendingPathComponent(name))
        if let image { cache[name] = image }
        return image
    }
}
