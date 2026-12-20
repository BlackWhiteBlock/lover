import Foundation
import Observation

struct PendingMediaUpload: Identifiable {
    let id: UUID
    let caption: String
    let mediaDate: String
    let previewData: Data
    let assetCount: Int
    var picks: [PickedMedia]
    var completed: Int
    var total: Int
    var fileFraction: Double = 0
    var phase: String
    var failed: Bool = false
    var errorText: String = ""

    var progress: Double {
        guard total > 0 else { return 0 }
        let current = min(max(fileFraction, 0), 1)
        return min(max((Double(completed) + current) / Double(total), 0), 1)
    }
}

/// 编辑时光保存中的详情预览。成功前详情页展示这份本地结果。
struct PendingMediaEdit {
    var mediaId: String
    var preview: MediaItem
    var caption: String
    var date: String
    var cells: [MediaDraftCell]
    var canEditAssets: Bool
    var progress: Double = 0
    var failed: Bool = false
    var errorText: String = ""
}

@MainActor
@Observable
final class NoticeCenter {
    enum Kind: Equatable {
        case success, error, info
        var symbol: String {
            switch self {
            case .success: return "checkmark.circle.fill"
            case .error: return "exclamationmark.circle"
            case .info: return "info.circle"
            }
        }
    }

    struct Item: Equatable, Identifiable {
        var id = UUID()
        var text: String
        var kind: Kind
        var isError: Bool { kind == .error }
    }

    private(set) var current: Item?
    private var dismissTask: Task<Void, Never>?

    func info(_ text: String) { show(text, kind: .info) }
    func success(_ text: String) { show(text, kind: .success) }
    func error(_ text: String) { show(text, kind: .error) }

    func clear() {
        dismissTask?.cancel()
        current = nil
    }

    private func show(_ text: String, kind: Kind) {
        dismissTask?.cancel()
        current = Item(text: text, kind: kind)
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(3.6))
            guard !Task.isCancelled else { return }
            current = nil
        }
    }
}

/// 对齐 `AppRepository` 里登录、恢复会话、建档、首页必需数据。
@MainActor
@Observable
final class AppRepository {
    var pendingPushTarget: String? = nil
    let session = SessionStore()
    let notices = NoticeCenter()
    let api: APIClient
    private var restoring = false
    private var bootstrapped = false
    private var bootstrapStarted = false
    private(set) var bootstrapFailed = false
    private var registeringPush = Set<String>()
    var mediaCursor: String?
    var loadingMore = false
    var mediaYear: Int?
    var mediaHasMore = false
    var letterHistoryFilter = "all"
    var mediaLoading = false
    var mediaLoadError: String?
    var mediaRequestEpoch = 0
    var pendingMediaUploads: [PendingMediaUpload] = []
    var mediaUploadTasks: [UUID: Task<Void, Never>] = [:]
    var pendingMediaEdit: PendingMediaEdit?
    var mediaEditSaved: MediaItem?
    var mediaEditTask: Task<Void, Never>?

    /// 默认自建 APIClient；测试可注入带 stub 会话的实例，行为不变。
    init(api: APIClient? = nil) {
        self.api = api ?? APIClient(sessionStore: session)
        session.onClear = { [weak self] in self?.resetMediaSession() }
    }

    func bootstrap() async {
        guard !bootstrapStarted else { return }
        bootstrapStarted = true
        bootstrapFailed = false
        do {
            try session.loadFromDisk()
        } catch {
            bootstrapStarted = false
            bootstrapFailed = true
            return
        }
        await restoreSession()
        bootstrapped = true
    }

    func sendSms(phone: String) async throws -> SendSmsResponse {
        try await api.sendSms(phone: phone)
    }

    func pnvsSdkInfo() async throws -> PnvsSdkInfo {
        try await api.pnvsSdkInfo()
    }

    func legalLinks() async throws -> LegalLinks {
        try await api.legalLinks()
    }

    func submitFeedback(name: String, contact: String, message: String) async throws {
        try await api.submitFeedback(name: name, contact: contact, message: message)
    }

    func loginWithPnvs(token: String) async throws {
        try await finishLogin(try await api.pnvsLogin(token: token))
    }

    func login(phone: String, code: String) async throws {
        try await finishLogin(try await api.login(phone: phone, code: code))
    }

    private func finishLogin(_ auth: AuthResponse) async throws {
        letterHistoryFilter = "all"
        try session.saveTokens(access: auth.accessToken, refresh: auth.refreshToken)
        let owner = session.generation
        do {
            let me = try await api.me()
            session.applyMe(me, clearContent: true)
            if session.profileCompleted {
                try await refreshHomeEssentials(fetchMe: false)
            } else {
                session.markReady()
            }
            await registerPushQuietly()
        } catch {
            if session.generation == owner { session.clearSession() }
            throw error
        }
    }

    func restoreSession() async {
        guard session.accessToken != nil else { return }
        let owner = session.generation
        restoring = true
        session.sessionReady = false
        defer { restoring = false }
        do {
            let me = try await api.me()
            session.applyMe(me, clearContent: false)
            if session.profileCompleted {
                try await refreshHomeEssentials(fetchMe: false)
            } else {
                session.markReady()
            }
            await registerPushQuietly()
        } catch {
            guard owner == session.generation else { return }
            session.markReady()
            if let backend = error as? BackendError, backend.isUnauthorized || session.accessToken == nil {
                notices.clear()
            } else {
                notices.error((error as? BackendError)?.message ?? "刷新失败，已显示缓存")
            }
        }
    }

    func completeOnboarding(nickname: String, gender: String, birthday: String, spaceName: String) async throws {
        let owner = session.generation
        session.sessionReady = false
        do {
            let result = try await api.onboarding(
                nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines),
                gender: gender,
                birthday: birthday,
                spaceName: spaceName.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            session.applyOnboarding(result)
            try await refreshHomeEssentials(fetchMe: true)
        } catch {
            if session.generation == owner, !session.sessionReady {
                session.markReady()
            }
            throw error
        }
    }

    func refreshSessionQuietly() async {
        guard bootstrapped, session.accessToken != nil, session.sessionLoaded, !restoring else { return }
        do {
            try await refreshHomeEssentials(fetchMe: true)
            await surfacePartnerNotices()
            await registerPushQuietly()
        } catch {
            if let backend = error as? BackendError, backend.isUnauthorized || session.accessToken == nil {
                notices.clear()
            }
        }
    }

    private func surfacePartnerNotices() async {
        guard session.linked else { return }
        guard let page = try? await api.unreadPartnerActivity() else { return }
        let outing = page.items.filter { $0.type.hasPrefix("outing_") && !$0.title.isEmpty }
        guard !outing.isEmpty else { return }
        // 对齐安卓：对方动态只走系统通知；回前台仍静默标记已读 + 刷新邀约状态。
        let ids = outing.map(\.id).filter { !$0.isEmpty }
        if !ids.isEmpty {
            _ = try? await api.markPartnerActivityRead(ids: ids)
        }
        await refreshOutingState()
    }

    func registerPushQuietly() async {
        let owner = session.generation
        guard session.accessToken != nil else { return }
        await LoverPush.ensureRegistered()
        guard owner == session.generation else { return }
        await reportPush(LoverPush.savedId())
    }

    func reportPush(_ id: String) async {
        guard session.accessToken != nil, !id.isEmpty else { return }
        let key = session.generation.uuidString + id
        guard registeringPush.insert(key).inserted else { return }
        defer { registeringPush.remove(key) }
        _ = try? await api.registerPush(registrationId: id, sandbox: LoverPush.sandbox)
    }

    func unregisterPushQuietly() async {
        let owner = session.generation
        let id = LoverPush.savedId()
        guard !id.isEmpty else { return }
        _ = try? await api.unregisterPush(registrationId: id)
        if owner == session.generation, id == LoverPush.savedId() { LoverPush.clear() }
    }

    func markRevealShown(_ linkId: String) {
        session.markRevealShown(linkId)
    }

    /// 空间首页必需数据。时光 / 纪念 / 信封的预热留到对应切片。
    func refreshHomeEssentials(fetchMe: Bool) async throws {
        let owner = session.generation
        let me: MeResponse?
        if fetchMe {
            me = try? await api.me()
        } else {
            me = nil
        }
        guard owner == session.generation else { throw CancellationError() }
        let bootstrap = try? await api.bootstrap()
        guard owner == session.generation else { throw CancellationError() }
        let couple = try? await api.coupleSpace()
        guard owner == session.generation else { throw CancellationError() }
        let pending = try? await api.pendingBinds()
        try Task.checkCancellation()
        guard owner == session.generation else { throw CancellationError() }
        if me == nil && bootstrap == nil && couple == nil && pending == nil {
            throw BackendError(code: "NETWORK_ERROR", message: "刷新失败，请检查网络后重试")
        }
        session.applyHome(me: me, bootstrap: bootstrap, couple: couple, pending: pending)
        await loadSecondary()
        guard owner == session.generation else { throw CancellationError() }
    }

    func outingPlaces() async throws -> OutingPlacesPage {
        try await api.outingPlaces()
    }

    func outingCities() async throws -> [String] {
        try await api.outingCities().cities.filter { !$0.isEmpty }
    }

    func outingCategories() async throws -> [String] {
        try await api.outingCategories().items.map(\.name).filter { !$0.isEmpty }
    }

    func visitedOutingPlaces() async throws -> [String] {
        try await api.visitedOutingPlaces().placeIds
    }

    func currentOuting() async throws -> OutingInviteDTO? {
        try await api.currentOuting().invite
    }

    /// 全部待回应邀约（含 role），对齐安卓 pendingOutings。
    func pendingOutings() async throws -> [OutingInviteDTO] {
        try await api.pendingOutings().items ?? []
    }

    func outingHistory() async throws -> [OutingHistoryItem] {
        try await api.outingHistory().items
    }

    func describeHere(latitude: Double, longitude: Double) async throws -> HereAddress {
        try await api.describeHere(latitude: latitude, longitude: longitude)
    }

    func createOuting(placeId: String, recordMemory: Bool, meetAt: String) async throws {
        _ = try await api.createOuting(placeId: placeId, recordMemory: recordMemory, meetAt: meetAt)
        await refreshOutingState()
    }

    func cancelOuting(id: String) async throws {
        try await api.cancelOuting(id: id)
        await refreshOutingState()
    }

    func acceptOuting(id: String) async throws {
        try await api.acceptOuting(id: id)
        await refreshOutingState()
    }

    func declineOuting(id: String) async throws {
        try await api.declineOuting(id: id)
        await refreshOutingState()
    }

    /// 取消/删除一条邀约记录（对齐安卓 abandon），完成后刷新邀约状态。
    func abandonOuting(id: String) async throws {
        try await api.abandonOuting(id: id)
        await refreshOutingState()
    }
}
