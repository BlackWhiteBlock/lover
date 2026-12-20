import SwiftUI
import UIKit

func stableSignedMediaCacheKey(_ url: String) -> String {
    let pattern = #"([?&])(?:token|e|sign|attname|expires|Expires|Signature)=[^&]*"#
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
        return url
    }
    let range = NSRange(url.startIndex..., in: url)
    var cleaned = regex.stringByReplacingMatches(in: url, range: range, withTemplate: "$1")
    cleaned = cleaned.replacingOccurrences(of: "?&", with: "?")
    cleaned = cleaned.replacingOccurrences(of: "&&", with: "&")
    if cleaned.hasSuffix("?") || cleaned.hasSuffix("&") {
        cleaned.removeLast()
    }
    return cleaned.isEmpty ? url : cleaned
}

actor SignedImageCache {
    static let shared = SignedImageCache()
    private let cache = NSCache<NSString, UIImage>()

    init() {
        cache.totalCostLimit = 64 * 1024 * 1024
        cache.countLimit = 120
    }

    func load(urlString: String?, cacheKey: String?, longEdge: Int = 1280) async -> UIImage? {
        let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty, let url = URL(string: raw) else { return nil }
        let identity = cacheKey.flatMap { $0.isEmpty ? nil : $0 } ?? stableSignedMediaCacheKey(raw)
        let key = "\(longEdge):\(identity)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        if url.isFileURL {
            guard let image = DisplayImageFit.thumbnail(at: url, longEdge: longEdge),
                  let cg = image.cgImage else { return nil }
            cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
            return image
        }
        guard let (file, response) = try? await URLSession.shared.download(from: url) else { return nil }
        defer { try? FileManager.default.removeItem(at: file) }
        guard !Task.isCancelled, let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              http.mimeType?.hasPrefix("video/") != true,
              let image = DisplayImageFit.thumbnail(at: file, longEdge: longEdge),
              let cg = image.cgImage else { return nil }
        cache.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image
    }
}

struct CachedSignedImage: View {
    var urlString: String?
    var cacheKey: String?
    var fit: ContentMode = .fill
    var onLoad: ((Bool) -> Void)? = nil
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: fit)
                }
            }
            .clipped()
            .task(id: urlString) {
                image = nil
                onLoad?(false)
                let loaded = await SignedImageCache.shared.load(urlString: urlString, cacheKey: cacheKey,
                                                                longEdge: fit == .fit ? 3072 : 1280)
                guard !Task.isCancelled else { return }
                image = loaded
                onLoad?(loaded != nil)
            }
    }
}
