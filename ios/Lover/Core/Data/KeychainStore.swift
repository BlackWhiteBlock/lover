import Foundation
import Security

enum KeychainStore {
    private static let service = "com.loverlyy.app"

    struct Pair: Codable {
        let access: String
        let refresh: String
    }

    private static let pairKey = "session.tokens.v2"
    private static let clearedKey = "lover.session.cleared"

    static func load() throws -> Pair? {
        guard !UserDefaults.standard.bool(forKey: clearedKey) else { return nil }
        if let data = try read(account: pairKey) {
            do { return try JSONDecoder().decode(Pair.self, from: data) }
            catch {
                // 重试无法修复损坏的内容，允许重新登录覆盖；不回退到旧令牌。
                NSLog("登录记录损坏，需要重新登录")
                return nil
            }
        }
        guard let access = try read(account: "accessToken"),
              let refresh = try read(account: "refreshToken"),
              let a = String(data: access, encoding: .utf8),
              let r = String(data: refresh, encoding: .utf8) else { return nil }
        let pair = Pair(access: a, refresh: r)
        // 先成功写入整对，再清理旧记录。迁移失败不破坏原有会话。
        do { try save(pair) } catch { NSLog("Keychain 迁移失败，稍后重试") }
        return pair
    }

    static func save(_ pair: Pair) throws {
        try write(JSONEncoder().encode(pair), account: pairKey)
        UserDefaults.standard.removeObject(forKey: clearedKey)
        delete(accounts: ["accessToken", "refreshToken"])
    }

    static func clear() {
        // 锁屏等原因导致删除失败时也不能在下次启动恢复已退出的会话。
        UserDefaults.standard.set(true, forKey: clearedKey)
        delete(accounts: [pairKey, "accessToken", "refreshToken"])
    }

    private static func delete(accounts: [String]) {
        for account in accounts {
            let status = SecItemDelete(baseQuery(account) as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound {
                NSLog("Keychain 删除失败，状态码 %d", status)
            }
        }
    }

    private static func baseQuery(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    private static func read(account: String) throws -> Data? {
        var query = baseQuery(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return data
    }

    private static func write(_ data: Data, account: String) throws {
        let base = baseQuery(account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            // Token 仅在设备解锁时可用，且不随备份迁移到其他设备。
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        var status = SecItemUpdate(base as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            let insert = base.merging(attributes) { _, new in new }
            status = SecItemAdd(insert as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw BackendError(code: "KEYCHAIN", message: "无法保存登录状态，请解锁后重试")
        }
    }
}
