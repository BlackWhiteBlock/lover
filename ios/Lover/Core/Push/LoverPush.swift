import Foundation

enum LoverPush {
    private static let defaultsKey = "lover.push.registrationId"

    static func savedId() -> String {
        UserDefaults.standard.string(forKey: defaultsKey) ?? ""
    }

    static func registrationId() -> String {
        let live = LoverPushBridge.registrationID()
        if !live.isEmpty {
            UserDefaults.standard.set(live, forKey: defaultsKey)
            return live
        }
        return savedId()
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
}
