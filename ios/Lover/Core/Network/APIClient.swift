import Foundation

struct BackendError: Error, LocalizedError {
    var code: String
    var message: String

    var errorDescription: String? { message }

    var isUnauthorized: Bool {
        if code == "UNAUTHORIZED" || code == "HTTP_401" { return true }
        return message.contains("令牌")
            || message.contains("过期")
            || message.contains("请先登录")
            || message.contains("会话已失效")
    }
}

/// 对齐 `TokenAuthenticator`：401 时单飞 refresh，失败才清会话。
@MainActor
final class APIClient {
    private let sessionStore: SessionStore
    private let urlSession: URLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var refreshTask: Task<Void, Error>?

    init(sessionStore: SessionStore) {
        self.sessionStore = sessionStore
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        urlSession = URLSession(configuration: config)
    }

    func sendSms(phone: String) async throws -> SendSmsResponse {
        try await send(SendSmsResponse.self, method: "POST", path: "api/auth/sms/send", body: ["phone": phone], authorize: false)
    }

    func login(phone: String, code: String) async throws -> AuthResponse {
        try await send(
            AuthResponse.self,
            method: "POST",
            path: "api/auth/sms/login",
            body: ["phone": phone, "code": code],
            authorize: false
        )
    }

    func me() async throws -> MeResponse {
        try await send(MeResponse.self, method: "GET", path: "api/me")
    }

    func onboarding(nickname: String, gender: String, birthday: String, spaceName: String) async throws -> OnboardingResponse {
        try await send(
            OnboardingResponse.self,
            method: "POST",
            path: "api/onboarding",
            body: [
                "nickname": nickname,
                "gender": gender,
                "birthday": birthday,
                "spaceName": spaceName,
            ]
        )
    }

    func bootstrap() async throws -> BootstrapResponse {
        try await send(BootstrapResponse.self, method: "GET", path: "api/bootstrap")
    }

    func coupleSpace() async throws -> CoupleSpaceSnapshot {
        try await send(CoupleSpaceSnapshot.self, method: "GET", path: "api/couple-space")
    }

    func pendingBinds() async throws -> PendingBindsResponse {
        try await send(PendingBindsResponse.self, method: "GET", path: "api/couple-binds/pending")
    }

    func outingPlaces() async throws -> OutingPlacesPage {
        try await send(OutingPlacesPage.self, method: "GET", path: "api/outing-places")
    }

    func outingCategories() async throws -> OutingCategoryPage {
        try await send(OutingCategoryPage.self, method: "GET", path: "api/outing-place-categories")
    }

    func visitedOutingPlaces() async throws -> VisitedPlacesPage {
        try await send(VisitedPlacesPage.self, method: "GET", path: "api/outings/visited-places")
    }

    func currentOuting() async throws -> CurrentOutingPage {
        try await send(CurrentOutingPage.self, method: "GET", path: "api/outings/current")
    }

    func createOuting(placeId: String, recordMemory: Bool) async throws -> OutingInviteDTO {
        try await sendJSON(
            OutingInviteDTO.self,
            method: "POST",
            path: "api/outings",
            body: CreateOutingBody(placeId: placeId, recordMemory: recordMemory)
        )
    }

    func cancelOuting(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/outings/\(id)/cancel", body: EmptyJSON())
    }

    func acceptOuting(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/outings/\(id)/accept", body: EmptyJSON())
    }

    func declineOuting(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/outings/\(id)/decline", body: EmptyJSON())
    }

    private func sendJSON<T: Decodable, Body: Encodable>(
        _ type: T.Type,
        method: String,
        path: String,
        body: Body?,
        retryUnauthorized: Bool = true
    ) async throws -> T {
        let usedToken = sessionStore.accessToken
        let payload = try body.map { try encoder.encode($0) }
        let (data, status) = try await executeData(method: method, path: path, body: payload, token: usedToken)
        if status == 401 && retryUnauthorized {
            try await refreshSingleFlight(failedAccessToken: usedToken)
            return try await sendJSON(type, method: method, path: path, body: body, retryUnauthorized: false)
        }
        if (200..<300).contains(status) {
            if data.isEmpty || T.self == DiscardBody.self {
                return DiscardBody() as! T
            }
            return try decoder.decode(T.self, from: data)
        }
        throw parseError(data: data, status: status)
    }

    private func executeData(method: String, path: String, body: Data?, token: String?) async throws -> (Data, Int) {
        let url = endpoint(path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        if let token, !token.isEmpty, isAPIHost(url) {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await urlSession.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (data, status)
        } catch {
            throw networkError(error)
        }
    }

    private func send<T: Decodable>(
        _ type: T.Type,
        method: String,
        path: String,
        body: [String: String]? = nil,
        authorize: Bool = true,
        retryUnauthorized: Bool = true
    ) async throws -> T {
        let usedToken = authorize ? sessionStore.accessToken : nil
        let (data, status) = try await execute(method: method, path: path, body: body, token: usedToken)
        if status == 401 && authorize && retryUnauthorized {
            let latest = sessionStore.accessToken
            if let latest, let usedToken, latest != usedToken {
                return try await send(type, method: method, path: path, body: body, authorize: true, retryUnauthorized: false)
            }
            try await refreshSingleFlight(failedAccessToken: usedToken)
            return try await send(type, method: method, path: path, body: body, authorize: true, retryUnauthorized: false)
        }
        if (200..<300).contains(status) {
            do {
                return try decoder.decode(T.self, from: data)
            } catch {
                throw BackendError(code: "DECODE", message: "服务器响应无法解析")
            }
        }
        throw parseError(data: data, status: status)
    }

    private func refreshSingleFlight(failedAccessToken: String?) async throws {
        if let refreshTask {
            try await refreshTask.value
            return
        }
        let task = Task { try await self.performRefresh(failedAccessToken: failedAccessToken) }
        refreshTask = task
        defer { refreshTask = nil }
        try await task.value
    }

    private func performRefresh(failedAccessToken: String?) async throws {
        let latest = sessionStore.accessToken
        if let latest, let failedAccessToken, latest != failedAccessToken {
            return
        }
        let refresh = sessionStore.refreshToken
        guard let refresh, !refresh.isEmpty else {
            sessionStore.clearSession()
            throw BackendError(code: "UNAUTHORIZED", message: "请先登录")
        }
        do {
            let (data, status) = try await execute(
                method: "POST",
                path: "api/auth/refresh",
                body: ["refreshToken": refresh],
                token: nil
            )
            guard (200..<300).contains(status) else {
                sessionStore.clearSession()
                throw parseError(data: data, status: status)
            }
            let tokens = try decoder.decode(TokenResponse.self, from: data)
            sessionStore.saveTokens(access: tokens.accessToken, refresh: tokens.refreshToken, holdSession: true)
        } catch let error as BackendError {
            sessionStore.clearSession()
            throw error
        } catch is DecodingError {
            sessionStore.clearSession()
            throw BackendError(code: "DECODE", message: "服务器响应无法解析")
        } catch {
            sessionStore.clearSession()
            throw networkError(error)
        }
    }

    private func execute(
        method: String,
        path: String,
        body: [String: String]?,
        token: String?
    ) async throws -> (Data, Int) {
        let url = endpoint(path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(body)
        }
        if let token, !token.isEmpty, isAPIHost(url) {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, response) = try await urlSession.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (data, status)
        } catch {
            throw networkError(error)
        }
    }

    private func endpoint(_ path: String) -> URL {
        let base = AppConfig.apiBaseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let suffix = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: base + "/" + suffix)!
    }

    private func isAPIHost(_ url: URL) -> Bool {
        let base = AppConfig.apiBaseURL
        return url.scheme == base.scheme && url.host == base.host && url.port == base.port
    }

    private func parseError(data: Data, status: Int) -> BackendError {
        if let envelope = try? decoder.decode(ApiErrorEnvelope.self, from: data) {
            return BackendError(code: envelope.error.code, message: envelope.error.message)
        }
        return BackendError(code: "HTTP_\(status)", message: "服务器请求失败（\(status)）")
    }

    private func networkError(_ error: Error) -> BackendError {
        if let backend = error as? BackendError { return backend }
        var message = "无法连接服务器"
        #if DEBUG
        message += "\n\(AppConfig.apiBaseURLString)\n\(error.localizedDescription)"
        #else
        message += "，请检查网络与后端地址"
        #endif
        return BackendError(code: "NETWORK_ERROR", message: message)
    }
}
