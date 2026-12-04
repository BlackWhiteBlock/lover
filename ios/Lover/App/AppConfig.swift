import Foundation

/// 接口地址写在 `Info.plist` 的 `LoverAPIBaseURL`。当前默认是生产地址。
enum AppConfig {
    static var apiBaseURL: URL {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "LoverAPIBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = "https://api.loverlyy.space/"
        let text = (raw?.isEmpty == false ? raw! : fallback)
        let withSlash = text.hasSuffix("/") ? text : text + "/"
        return URL(string: withSlash) ?? URL(string: fallback)!
    }

    static var apiBaseURLString: String {
        apiBaseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
