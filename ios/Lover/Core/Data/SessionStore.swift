import Foundation
import Observation

/// Token 在 Keychain；其余会话在 UserDefaults。对齐 `TokenStore.kt` 的内存态语义。
@MainActor
@Observable
final class SessionStore {
    private static let diskKey = "lover.session.v1"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private(set) var generation = UUID()
    @ObservationIgnored var onClear: (() -> Void)?
    private(set) var sessionLoaded = false
    var sessionReady = false
    var accessToken: String?
    var refreshToken: String?
    var user: User?
    var activeSpaceId: String?
    var personalSpaceId: String?
    var loverSpaceId: String?
    var profileCompleted = false
    var linked = false
    var coupleLinkId: String?
    var lovingDays: Int?
    var needsTogetherDate = false
    var dailyQuote: DailyQuote?
    var coupleThemeRevealShownLinkId: String?
    var spaceName: String?
    var togetherDate: String?
    var members: [CoupleMember] = []
    var incomingBinds: [IncomingBind] = []
    var outgoingBind: OutgoingBind?
    var pendingUnbinding: UnbindingRequest?
    var media: [MediaItem] = []
    var anniversaries: [Anniversary] = []
    var letters: [Letter] = []
    var mediaUnread = 0
    var letterUnread = 0
    var mediaYears: [Int] = []
    var currentOuting: OutingInviteDTO?
    var pendingOutingMemories: [PendingOutingMemory] = []
    var pendingOutings: [OutingInviteDTO] = []

    func loadFromDisk() throws {
        let pair = try KeychainStore.load()
        accessToken = pair?.access
        refreshToken = pair?.refresh
        // 没有可用的令牌对时，不能把旧账号的资料带入下次登录。
        guard accessToken?.isEmpty == false, refreshToken?.isEmpty == false else {
            accessToken = nil
            refreshToken = nil
            sessionLoaded = true
            return
        }
        if let data = UserDefaults.standard.data(forKey: Self.diskKey) {
            if let disk = try? decoder.decode(SessionDisk.self, from: data) {
                apply(disk)
                // 读取旧版本缓存后立即按最小字段集覆写，清除曾落盘的敏感资料。
                persist()
            } else {
                UserDefaults.standard.removeObject(forKey: Self.diskKey)
            }
        }
        sessionLoaded = true
    }

    func saveTokens(access: String, refresh: String, holdSession: Bool = false) throws {
        guard !access.isEmpty, !refresh.isEmpty else {
            throw BackendError(code: "DECODE", message: "服务器未返回完整登录信息")
        }
        try KeychainStore.save(.init(access: access, refresh: refresh))
        accessToken = access
        refreshToken = refresh
        if !holdSession {
            generation = UUID()
            sessionReady = false
        }
        persist()
    }

    func clearSession() {
        generation = UUID()
        onClear?()
        accessToken = nil
        refreshToken = nil
        user = nil
        activeSpaceId = nil
        personalSpaceId = nil
        loverSpaceId = nil
        profileCompleted = false
        linked = false
        coupleLinkId = nil
        lovingDays = nil
        needsTogetherDate = false
        dailyQuote = nil
        spaceName = nil
        togetherDate = nil
        members = []
        incomingBinds = []
        outgoingBind = nil
        pendingUnbinding = nil
        media = []
        anniversaries = []
        letters = []
        mediaUnread = 0
        letterUnread = 0
        mediaYears = []
        currentOuting = nil
        pendingOutingMemories = []
        pendingOutings = []
        sessionReady = true
        sessionLoaded = true
        KeychainStore.clear()
        UserDefaults.standard.removeObject(forKey: Self.diskKey)
    }

    func applyMe(_ me: MeResponse, clearContent: Bool) {
        user = me.user
        activeSpaceId = me.activeSpaceId
        personalSpaceId = me.personalSpaceId ?? me.user.personalSpaceId
        loverSpaceId = me.loverSpaceId
        profileCompleted = me.profileCompleted || me.user.profileCompleted
        linked = me.linked
        if clearContent || !profileCompleted {
            lovingDays = nil
            needsTogetherDate = false
            dailyQuote = nil
            coupleLinkId = nil
        }
        persist()
    }

    func applyOnboarding(_ result: OnboardingResponse) {
        var next = result.user
        next.profileCompleted = true
        next.personalSpaceId = result.personalSpaceId
        user = next
        personalSpaceId = result.personalSpaceId
        activeSpaceId = result.personalSpaceId
        profileCompleted = true
        linked = false
        persist()
    }

    func applyHome(
        me: MeResponse?,
        bootstrap: BootstrapResponse?,
        couple: CoupleSpaceSnapshot?,
        pending: PendingBindsResponse?
    ) {
        if let me {
            user = me.user
            activeSpaceId = me.activeSpaceId ?? bootstrap?.space?.id ?? couple?.id ?? activeSpaceId
            personalSpaceId = me.personalSpaceId ?? couple?.personalSpaceId ?? personalSpaceId
            loverSpaceId = me.loverSpaceId ?? couple?.loverSpaceId ?? loverSpaceId
            profileCompleted = me.profileCompleted || me.user.profileCompleted
        } else {
            activeSpaceId = bootstrap?.space?.id ?? couple?.id ?? activeSpaceId
            personalSpaceId = couple?.personalSpaceId ?? personalSpaceId
            loverSpaceId = couple?.loverSpaceId ?? loverSpaceId
        }
        linked = me?.linked == true || bootstrap?.linked == true || couple?.linked == true
        coupleLinkId = bootstrap?.coupleLinkId ?? couple?.coupleLinkId ?? coupleLinkId
        if let days = bootstrap?.lovingJourney?.days {
            lovingDays = days
        }
        if let needs = bootstrap?.lovingJourney?.needsTogetherDate {
            needsTogetherDate = needs
        }
        if let quote = bootstrap?.dailyQuote {
            dailyQuote = quote
        }
        if let couple {
            if let name = couple.name { spaceName = name }
            togetherDate = couple.togetherDate ?? togetherDate
            if let members = couple.members { self.members = members }
            pendingUnbinding = couple.pendingUnbinding
            if let incoming = couple.pendingIncomingBinds { incomingBinds = incoming }
            if let outgoing = couple.pendingOutgoingBind { outgoingBind = outgoing }
        }
        if let pending {
            incomingBinds = pending.incoming ?? []
            outgoingBind = pending.outgoing?.first
        }
        if media.isEmpty, let recent = bootstrap?.recentMedia, !recent.isEmpty {
            media = recent.sorted { $0.mediaDate > $1.mediaDate }
        }
        sessionReady = true
        persist()
    }

    func markRevealShown(_ linkId: String) {
        guard !linkId.isEmpty else { return }
        coupleThemeRevealShownLinkId = linkId
        persist()
    }

    func markReady() {
        sessionReady = true
        persist()
    }

    private func apply(_ disk: SessionDisk) {
        user = disk.user?.user
        activeSpaceId = disk.activeSpaceId
        personalSpaceId = disk.personalSpaceId
        loverSpaceId = disk.loverSpaceId
        profileCompleted = disk.profileCompleted
        linked = disk.linked
        coupleLinkId = disk.coupleLinkId
        lovingDays = disk.lovingDays
        needsTogetherDate = disk.needsTogetherDate
        dailyQuote = disk.dailyQuote
        coupleThemeRevealShownLinkId = disk.coupleThemeRevealShownLinkId
    }

    private func persist() {
        let disk = SessionDisk(
            user: user.map(SessionUserCache.init),
            activeSpaceId: activeSpaceId,
            personalSpaceId: personalSpaceId,
            loverSpaceId: loverSpaceId,
            profileCompleted: profileCompleted,
            linked: linked,
            coupleLinkId: coupleLinkId,
            lovingDays: lovingDays,
            needsTogetherDate: needsTogetherDate,
            dailyQuote: dailyQuote,
            coupleThemeRevealShownLinkId: coupleThemeRevealShownLinkId
        )
        if let data = try? encoder.encode(disk) {
            UserDefaults.standard.set(data, forKey: Self.diskKey)
        }
    }
}
