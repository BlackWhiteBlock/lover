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

    func load(urlString: String?, cacheKey: String?) async -> UIImage? {
        let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty, let url = URL(string: raw) else { return nil }
        let key = (cacheKey?.isEmpty == false ? cacheKey! : stableSignedMediaCacheKey(raw)) as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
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
                let loaded = await SignedImageCache.shared.load(urlString: urlString, cacheKey: cacheKey)
                guard !Task.isCancelled else { return }
                image = loaded
                onLoad?(loaded != nil)
            }
    }
}
