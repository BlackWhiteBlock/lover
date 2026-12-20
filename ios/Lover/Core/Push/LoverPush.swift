import Foundation
import UIKit
import UserNotifications

@MainActor
enum LoverPush {
    static var onToken: ((String) -> Void)?
    static var onNotification: (() -> Void)?
    static var onNotificationTap: ((String?) -> Void)?
    static var pendingTarget: String?
    private static let defaultsKey = "lover.push.registrationId"
    private static let sandboxKey = "lover.push.sandbox"

    static func savedId() -> String {
        guard let savedSandbox = UserDefaults.standard.object(forKey: sandboxKey) as? Bool,
              savedSandbox == sandbox else {
            return ""
        }
        return UserDefaults.standard.string(forKey: defaultsKey) ?? ""
    }

    static func save(_ token: String) {
        guard !token.isEmpty else { return }
        UserDefaults.standard.set(token, forKey: defaultsKey)
        UserDefaults.standard.set(sandbox, forKey: sandboxKey)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        UserDefaults.standard.removeObject(forKey: sandboxKey)
    }

    /// 调试包走 APNs 沙盒，正式包走生产。服务端按这个标记选地址。
    static var sandbox: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    @MainActor
    static func ensureRegistered() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        UIApplication.shared.registerForRemoteNotifications()
    }
}

final class LoverAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        LoverPush.save(token)
        LoverPush.onToken?(token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NSLog("LoverPush 注册失败 %@", error.localizedDescription)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        LoverPush.onNotification?()
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let target = response.notification.request.content.userInfo["target"] as? String
        if let target, !target.isEmpty {
            LoverPush.pendingTarget = target
        }
        LoverPush.onNotificationTap?(target)
    }
}
