import Foundation
import ImageIO
import UIKit

/// 只压七牛同步缩略图吃不下的照片。规格内的原图原样返回。
enum DisplayImageFit {
    private static let qiniuSyncBytes = 20 * 1024 * 1024
    private static let pixelMax = 150_000_000
    private static let sideMax = 30_000

    static func fit(_ data: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return data }
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard overSpec(bytes: data.count, width: width, height: height) else { return data }
        guard let jpeg = shrink(source) else { return data }
        if jpeg.count > qiniuSyncBytes { return data }
        return jpeg
    }

    private static func overSpec(bytes: Int, width: Int, height: Int) -> Bool {
        if bytes > qiniuSyncBytes { return true }
        if width <= 0 || height <= 0 { return false }
        if width > sideMax || height > sideMax { return true }
        return width * height > pixelMax
    }

    private static func shrink(_ source: CGImageSource) -> Data? {
        let edges = [4096, 3072, 2048]
        let qualities: [CGFloat] = [0.85, 0.75, 0.6]
        for edge in edges {
            guard let image = thumbnail(source, longEdge: edge) else { return nil }
            for quality in qualities {
                guard let jpeg = image.jpegData(compressionQuality: quality), !jpeg.isEmpty else { continue }
                if jpeg.count <= qiniuSyncBytes { return jpeg }
            }
        }
        return nil
    }

    static func thumbnail(at url: URL, longEdge: Int) -> UIImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else { return nil }
        return thumbnail(source, longEdge: longEdge)
    }

    static func previewJPEG(at url: URL) -> Data? {
        thumbnail(at: url, longEdge: 512)?.jpegData(compressionQuality: 0.8)
    }

    private static func thumbnail(_ source: CGImageSource, longEdge: Int) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: longEdge,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
