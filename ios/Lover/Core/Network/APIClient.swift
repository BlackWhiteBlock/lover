import Foundation

@MainActor
protocol SessionStoring: AnyObject {
    var accessToken: String? { get }
    var refreshToken: String? { get }

    func saveTokens(access: String, refresh: String, holdSession: Bool)
    func clearSession()
}

extension SessionStore: SessionStoring {}

private final class UploadBodyDelegate: NSObject, URLSessionTaskDelegate, URLSessionDataDelegate {
    private let onFraction: (Double) -> Void
    private var received = Data()
    private var continuation: CheckedContinuation<(Data, URLResponse), Error>?

    init(onFraction: @escaping (Double) -> Void) {
        self.onFraction = onFraction
    }

    func result(for task: URLSessionTask) async throws -> (Data, URLResponse) {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        guard totalBytesExpectedToSend > 0 else { return }
        onFraction(Double(totalBytesSent) / Double(totalBytesExpectedToSend))
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        received.append(data)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session.finishTasksAndInvalidate() }
        if let error {
            continuation?.resume(throwing: error)
        } else if let response = task.response {
            continuation?.resume(returning: (received, response))
        } else {
            continuation?.resume(throwing: BackendError(code: "UPLOAD_FAILED", message: "上传没有响应"))
        }
        continuation = nil
    }
}

private struct MarkAllReadBody: Encodable {
    var all: Bool
}

struct LegalLinks: Decodable {
    var privacyUrl: String = ""
    var termsUrl: String = ""
}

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

/// 对齐 `TokenAuthenticator`：401 时单飞 refresh，令牌确认失效才清会话。
@MainActor
final class APIClient {
    private let sessionStore: any SessionStoring
    private let urlSession: URLSession
    private let baseURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var refreshTask: Task<Void, Error>?

    init(
        sessionStore: any SessionStoring,
        urlSession: URLSession? = nil,
        baseURL: URL = AppConfig.apiBaseURL
    ) {
        self.sessionStore = sessionStore
        self.baseURL = baseURL
        if let urlSession {
            self.urlSession = urlSession
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            self.urlSession = URLSession(configuration: config)
        }
    }

    func sendSms(phone: String) async throws -> SendSmsResponse {
        try await send(SendSmsResponse.self, method: "POST", path: "api/auth/sms/send", body: ["phone": phone], authorize: false)
    }

    func legalLinks() async throws -> LegalLinks {
        try await send(LegalLinks.self, method: "GET", path: "api/legal-links", authorize: false)
    }

    func submitFeedback(name: String, contact: String, message: String) async throws {
        struct Ack: Decodable { let ok: Bool }
        _ = try await send(
            Ack.self,
            method: "POST",
            path: "api/feedback",
            body: ["name": name, "contact": contact, "message": message, "source": "app"],
            authorize: false
        )
    }

    func pnvsSdkInfo() async throws -> PnvsSdkInfo {
        try await send(PnvsSdkInfo.self, method: "GET", path: "api/auth/pnvs/sdk-info?platform=ios", authorize: false)
    }

    func pnvsLogin(token: String) async throws -> AuthResponse {
        try await send(AuthResponse.self, method: "POST", path: "api/auth/pnvs/login", body: ["loginToken": token], authorize: false)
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

    func outingCities() async throws -> OutingCitiesPage {
        try await send(OutingCitiesPage.self, method: "GET", path: "api/outing-cities")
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

    func pendingOutings() async throws -> OutingPendingList {
        try await send(OutingPendingList.self, method: "GET", path: "api/outings/pending")
    }

    func unreadPartnerActivity() async throws -> PartnerActivityPage {
        try await send(PartnerActivityPage.self, method: "GET", path: "api/activity?unreadOnly=true&limit=20")
    }

    func markPartnerActivityRead(ids: [String]) async throws {
        struct Ack: Decodable { var ok: Bool? }
        struct Body: Encodable { var ids: [String] }
        _ = try await sendJSON(Ack.self, method: "POST", path: "api/activity/read", body: Body(ids: ids))
    }

    func outingHistory() async throws -> OutingHistoryPage {
        try await send(OutingHistoryPage.self, method: "GET", path: "api/outings/history")
    }

    func describeHere(latitude: Double, longitude: Double) async throws -> HereAddress {
        try await sendJSON(
            HereAddress.self,
            method: "POST",
            path: "api/outings/here",
            body: HereBody(latitude: latitude, longitude: longitude)
        )
    }

    func createOuting(placeId: String, recordMemory: Bool, meetAt: String) async throws -> OutingInviteDTO {
        try await sendJSON(
            OutingInviteDTO.self,
            method: "POST",
            path: "api/outings",
            body: CreateOutingBody(placeId: placeId, recordMemory: recordMemory, meetAt: meetAt)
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

    func completeOuting(id: String) async throws -> OutingCompleteResult {
        try await sendJSON(OutingCompleteResult.self, method: "POST", path: "api/outings/\(id)/complete", body: EmptyJSON())
    }

    /// 为已完成邀约创建（或幂等复用）补记草稿，返回补记页所需的完整载荷。
    func makeupOutingMemory(id: String) async throws -> PendingOutingMemory {
        try await sendJSON(PendingOutingMemory.self, method: "POST", path: "api/outings/\(id)/memory", body: EmptyJSON())
    }

    func favoriteOutingPlaces() async throws -> FavoritePlacesPage {
        try await send(FavoritePlacesPage.self, method: "GET", path: "api/outings/favorite-places")
    }

    func favoriteOutingPlace(placeId: String) async throws {
        struct Body: Encodable { var placeId: String }
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/outings/favorite-places", body: Body(placeId: placeId))
    }

    /// 对齐安卓 `ApiService.unfavoriteOutingPlace`：DELETE 真实发出，不退化成其他方法。
    func unfavoriteOutingPlace(placeId: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "DELETE", path: "api/outings/favorite-places/\(placeId)", body: Optional<String>.none)
    }

    func abandonOuting(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "DELETE", path: "api/outings/\(id)", body: Optional<String>.none)
    }

    func pendingOutingMemories() async throws -> PendingOutingList {
        try await send(PendingOutingList.self, method: "GET", path: "api/outings/pending-memories")
    }

    func media(cursor: String?, year: Int?) async throws -> ItemPage<MediaItem> {
        var path = "api/media?limit=30"
        if let cursor, !cursor.isEmpty {
            path += "&cursor=\(cursor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cursor)"
        }
        if let year { path += "&year=\(year)" }
        return try await send(ItemPage<MediaItem>.self, method: "GET", path: path)
    }

    func mediaYears() async throws -> MediaYearsResponse {
        try await send(MediaYearsResponse.self, method: "GET", path: "api/media/years")
    }

    func mediaSameDay(date: String) async throws -> SameDayMediaPage {
        let encoded = date.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? date
        return try await send(SameDayMediaPage.self, method: "GET", path: "api/media/same-day?date=\(encoded)")
    }

    func mediaUnreadSummary() async throws -> UnreadSummary {
        try await send(UnreadSummary.self, method: "GET", path: "api/media/unread-summary")
    }

    func mediaUnread(cursor: String?) async throws -> MediaUnreadPage {
        var path = "api/media/unread?limit=30"
        if let cursor, !cursor.isEmpty {
            path += "&cursor=\(cursor.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cursor)"
        }
        return try await send(MediaUnreadPage.self, method: "GET", path: path)
    }

    func markMediaRead(id: String) async throws -> UnreadSummary {
        try await sendJSON(UnreadSummary.self, method: "POST", path: "api/media/\(id)/read", body: EmptyJSON())
    }

    func markAllMediaRead() async throws -> UnreadSummary {
        try await sendJSON(UnreadSummary.self, method: "POST", path: "api/media/read", body: MarkAllReadBody(all: true))
    }

    func mediaDetail(id: String) async throws -> MediaItem {
        try await send(MediaItem.self, method: "GET", path: "api/media/\(id)")
    }

    func createMedia(_ body: CreateMediaBody) async throws -> MediaItem {
        try await sendJSON(MediaItem.self, method: "POST", path: "api/media", body: body)
    }

    func updateMedia(id: String, body: UpdateMediaBody) async throws -> MediaItem {
        try await sendJSON(MediaItem.self, method: "PATCH", path: "api/media/\(id)", body: body)
    }

    func deleteMedia(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "DELETE", path: "api/media/\(id)", body: Optional<String>.none)
    }

    func anniversaries() async throws -> ItemPage<Anniversary> {
        try await send(ItemPage<Anniversary>.self, method: "GET", path: "api/anniversaries")
    }

    func createAnniversary(_ body: AnniversaryBody) async throws -> Anniversary {
        try await sendJSON(Anniversary.self, method: "POST", path: "api/anniversaries", body: body)
    }

    func updateAnniversary(id: String, body: AnniversaryBody) async throws -> Anniversary {
        try await sendJSON(Anniversary.self, method: "PATCH", path: "api/anniversaries/\(id)", body: body)
    }

    func deleteAnniversary(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "DELETE", path: "api/anniversaries/\(id)", body: Optional<String>.none)
    }

    func letters(filter: String = "all") async throws -> ItemPage<Letter> {
        try await send(ItemPage<Letter>.self, method: "GET", path: "api/letters?filter=\(filter)")
    }

    func letterUnreadSummary() async throws -> UnreadSummary {
        try await send(UnreadSummary.self, method: "GET", path: "api/letters/unread-summary")
    }

    func letterDetail(id: String) async throws -> Letter {
        try await send(Letter.self, method: "GET", path: "api/letters/\(id)")
    }

    func openLetter(id: String) async throws -> Letter {
        try await sendJSON(Letter.self, method: "POST", path: "api/letters/\(id)/open", body: EmptyJSON())
    }

    func createLetter(_ body: LetterBody) async throws -> Letter {
        try await sendJSON(Letter.self, method: "POST", path: "api/letters", body: body)
    }

    func deleteLetter(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "DELETE", path: "api/letters/\(id)", body: Optional<String>.none)
    }

    func logout() async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/auth/logout", body: EmptyJSON())
    }

    func deleteAccount() async throws {
        struct ConfirmDelete: Encodable { let confirm: Bool }
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/account/deletion", body: ConfirmDelete(confirm: true))
    }

    func sendCurrentPhoneCode() async throws -> SendSmsResponse {
        try await send(SendSmsResponse.self, method: "POST", path: "api/account/phone/current/code", body: [:])
    }

    func verifyCurrentPhone(code: String) async throws -> String {
        struct Response: Decodable { let proof: String }
        return try await send(Response.self, method: "POST", path: "api/account/phone/current", body: ["code": code]).proof
    }

    func sendPhoneCode(phone: String, proof: String) async throws -> SendSmsResponse {
        try await send(SendSmsResponse.self, method: "POST", path: "api/account/phone/code", body: ["phone": phone, "proof": proof])
    }

    func changePhone(phone: String, code: String, proof: String) async throws -> User {
        struct Response: Decodable { let user: User }
        return try await send(Response.self, method: "POST", path: "api/account/phone", body: ["phone": phone, "code": code, "proof": proof]).user
    }

    func createBind(phone: String) async throws -> OutgoingBind {
        try await sendJSON(OutgoingBind.self, method: "POST", path: "api/couple-binds", body: ["phone": phone])
    }

    func lookupUser(phone: String) async throws -> UserLookupResponse {
        let encoded = phone.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? phone
        return try await sendJSON(
            UserLookupResponse.self,
            method: "GET",
            path: "api/users/lookup?phone=\(encoded)",
            body: Optional<String>.none
        )
    }

    func acceptBind(id: String) async throws -> AcceptBindResponse {
        try await sendJSON(AcceptBindResponse.self, method: "POST", path: "api/couple-binds/\(id)/accept", body: EmptyJSON())
    }

    func rejectBind(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/couple-binds/\(id)/reject", body: EmptyJSON())
    }

    func cancelBind(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/couple-binds/\(id)/cancel", body: EmptyJSON())
    }

    func updateCoupleLink(name: String?, togetherDate: String?) async throws {
        _ = try await sendJSON(
            DiscardBody.self,
            method: "PATCH",
            path: "api/couple-link",
            body: CoupleLinkBody(name: name, togetherDate: togetherDate)
        )
    }

    func updateCoupleSpace(name: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "PATCH", path: "api/couple-space", body: ["name": name])
    }

    func patchMe(_ body: PatchMeBody) async throws -> MeUserResponse {
        try await sendJSON(MeUserResponse.self, method: "PATCH", path: "api/me", body: body)
    }

    func requestUnbinding(reason: String?) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/couple-space/unbinding", body: UnbindBody(reason: reason))
    }

    func confirmUnbinding(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/couple-space/unbinding/\(id)/confirm", body: EmptyJSON())
    }

    func cancelUnbinding(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/couple-space/unbinding/\(id)/cancel", body: EmptyJSON())
    }

    func registerPush(registrationId: String, sandbox: Bool) async throws {
        struct Body: Encodable {
            var registrationId: String
            var platform = "ios"
            var vendor = "apns"
            var sandbox: Bool
        }
        _ = try await sendJSON(DiscardBody.self, method: "PUT", path: "api/push/device", body: Body(registrationId: registrationId, sandbox: sandbox))
    }

    func unregisterPush(registrationId: String) async throws {
        struct Body: Encodable { var registrationId: String }
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/push/device/unregister", body: Body(registrationId: registrationId))
    }

    func signAsset(id: String, variant: String) async throws -> SignedURL {
        try await sendJSON(SignedURL.self, method: "POST", path: "api/media-assets/\(id)/sign", body: SignBody(variant: variant))
    }

    func assetToken(fileName: String, mimeType: String, sizeBytes: Int, purpose: String) async throws -> UploadGrant {
        try await sendJSON(
            UploadGrant.self,
            method: "POST",
            path: "api/media-assets/token",
            body: TokenBody(fileName: fileName, mimeType: mimeType, sizeBytes: sizeBytes, purpose: purpose)
        )
    }

    func completeAsset(id: String) async throws {
        _ = try await sendJSON(DiscardBody.self, method: "POST", path: "api/media-assets/complete", body: AssetComplete(assetId: id))
    }

    func upload(
        grant: UploadGrant,
        data: Data,
        fileName: String,
        mime: String,
        onFraction: (@MainActor (Double) -> Void)? = nil
    ) async throws {
        let boundary = "LoverBoundary\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        if grant.provider == "qiniu" {
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"token\"\r\n\r\n\(grant.uploadToken)\r\n")
            let key = grant.uploadFields?["key"] ?? grant.objectKey
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"key\"\r\n\r\n\(key)\r\n")
            for (name, value) in (grant.uploadFields ?? [:]).sorted(by: { $0.key < $1.key }) where !["token", "key", "file"].contains(name) {
                append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
            }
        } else if grant.provider != "local" {
            throw BackendError(code: "UNSUPPORTED_STORAGE_PROVIDER", message: "不支持的存储服务：\(grant.provider)")
        }
        append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\nContent-Type: \(mime)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")
        guard let url = URL(string: grant.uploadUrl) else {
            throw BackendError(code: "UPLOAD_FAILED", message: "上传地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        if grant.provider == "local" {
            request.setValue("Bearer \(grant.uploadToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body
        let (responseData, response) = try await sendUpload(request, body: body, onFraction: onFraction)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw BackendError(
                code: "UPLOAD_FAILED",
                message: Self.uploadErrorMessage(
                    status: status,
                    data: responseData,
                    isVideo: mime.lowercased().hasPrefix("video")
                )
            )
        }
    }

    private func sendUpload(
        _ request: URLRequest,
        body: Data,
        onFraction: (@MainActor (Double) -> Void)?
    ) async throws -> (Data, URLResponse) {
        let stubbed = !(urlSession.configuration.protocolClasses ?? []).isEmpty
        if stubbed || onFraction == nil {
            return try await urlSession.data(for: request)
        }
        var uploading = request
        uploading.httpBody = nil
        let delegate = UploadBodyDelegate { fraction in
            Task { @MainActor in onFraction?(fraction) }
        }
        let session = URLSession(configuration: urlSession.configuration, delegate: delegate, delegateQueue: nil)
        let task = session.uploadTask(with: uploading, from: body)
        return try await delegate.result(for: task)
    }

    /// 对齐安卓 `AssetUploader.uploadError`：把存储直传的校验错误翻译成友好文案，并按图片/视频区分。
    static func uploadErrorMessage(status: Int, data: Data, isVideo: Bool) -> String {
        if status == 413 {
            return "上传被拒绝（413）：文件过大。若走服务器中转请把 Nginx client_max_body_size 调到 300m；也可压缩后再试"
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        guard let parsed = uploadMessage(from: raw)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !parsed.isEmpty else {
            return "媒体上传失败（\(status)）"
        }
        let lower = parsed.lowercased()
        if lower.contains("size") || lower.contains("fsize") {
            return isVideo ? "视频大小校验失败，请重试或换一段较短视频" : "图片大小校验失败，请重试或换一张图片"
        }
        if lower.contains("mime") {
            return isVideo ? "不支持该视频格式，请转换为常见 MP4 后再试" : "图片格式校验未通过，请换一张 JPG/PNG 照片后再试"
        }
        return parsed
    }

    private static func uploadMessage(from raw: String) -> String? {
        guard let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let error = object["error"] {
            if let dict = error as? [String: Any], let message = dict["message"] as? String { return message }
            if let string = error as? String { return string }
        }
        return object["message"] as? String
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
            let latest = sessionStore.accessToken
            if let latest, let usedToken, latest != usedToken {
                return try await sendJSON(type, method: method, path: path, body: body, retryUnauthorized: false)
            }
            try await refreshSingleFlight(failedAccessToken: usedToken)
            return try await sendJSON(type, method: method, path: path, body: body, retryUnauthorized: false)
        }
        if (200..<300).contains(status) {
            if data.isEmpty || T.self == DiscardBody.self {
                return DiscardBody() as! T
            }
            return try decoder.decode(T.self, from: data)
        }
        throw parseError(data: data, status: status, method: method, path: path)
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
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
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
        throw parseError(data: data, status: status, method: method, path: path)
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
            throw BackendError(code: "UNAUTHORIZED", message: "访问令牌无效或已过期")
        }
        do {
            let (data, status) = try await execute(
                method: "POST",
                path: "api/auth/refresh",
                body: ["refreshToken": refresh],
                token: nil
            )
            guard (200..<300).contains(status) else {
                if Self.shouldInvalidateSessionAfterRefresh(status: status) {
                    invalidateSessionIfCurrent(refreshToken: refresh, failedAccessToken: failedAccessToken)
                }
                throw parseError(data: data, status: status, method: "POST", path: "api/auth/refresh")
            }
            let tokens = try decoder.decode(TokenResponse.self, from: data)
            sessionStore.saveTokens(access: tokens.accessToken, refresh: tokens.refreshToken, holdSession: true)
        } catch is DecodingError {
            throw BackendError(code: "DECODE", message: "服务器响应无法解析")
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as BackendError {
            throw error
        } catch {
            throw networkError(error)
        }
    }

    private func invalidateSessionIfCurrent(refreshToken: String, failedAccessToken: String?) {
        if sessionStore.refreshToken == refreshToken || sessionStore.accessToken == failedAccessToken {
            sessionStore.clearSession()
        }
    }

    /// refresh token 被服务端明确拒绝时会话才失效；请求格式、限流、网络波动和 5xx 保留会话供稍后重试。
    static func shouldInvalidateSessionAfterRefresh(status: Int) -> Bool {
        status == 401 || status == 403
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
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw networkError(error)
        }
    }

    private func endpoint(_ path: String) -> URL {
        let base = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let suffix = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: base + "/" + suffix)!
    }

    private func isAPIHost(_ url: URL) -> Bool {
        let base = baseURL
        return url.scheme == base.scheme && url.host == base.host && url.port == base.port
    }

    private func parseError(data: Data, status: Int, method: String = "", path: String = "") -> BackendError {
        let detail = failureDetail(method: method, path: path, data: data)
        if let envelope = try? decoder.decode(ApiErrorEnvelope.self, from: data) {
            let message = detail.isEmpty ? envelope.error.message : "\(envelope.error.message)\n\(detail)"
            return BackendError(code: envelope.error.code, message: message)
        }
        let headline = "服务器请求失败（\(status)）"
        let message = detail.isEmpty ? headline : "\(headline)\n\(detail)"
        return BackendError(code: "HTTP_\(status)", message: message)
    }

    private func failureDetail(method: String, path: String, data: Data) -> String {
        let whereText = [method, path].filter { !$0.isEmpty }.joined(separator: " ")
        let raw = String(data: data, encoding: .utf8) ?? ""
        let stripped = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let text = stripped.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        let excerpt = String(text.prefix(120))
        return [whereText, excerpt].filter { !$0.isEmpty }.joined(separator: "\n")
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
