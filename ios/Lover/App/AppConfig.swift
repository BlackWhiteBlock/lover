import Foundation

/// 安卓模拟器默认 `http://10.0.2.2:4000/`。iOS 模拟器访问本机用 `127.0.0.1`。
/// 修改 `Info.plist` 的 `LoverAPIBaseURL` 即可，不必改代码。
enum AppConfig {
    static var apiBaseURL: URL {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "LoverAPIBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = "http://127.0.0.1:4000/"
        let text = (raw?.isEmpty == false ? raw! : fallback)
        let withSlash = text.hasSuffix("/") ? text : text + "/"
        return URL(string: withSlash) ?? URL(string: fallback)!
    }

    static var apiBaseURLString: String {
        apiBaseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
