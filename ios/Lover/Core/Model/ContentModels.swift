import Foundation

struct CoupleMember: Decodable, Equatable, Identifiable {
    var id: String
    var nickname: String
    var avatarUrl: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        nickname = c.flex(String.self, .nickname) ?? ""
        avatarUrl = c.flex(String.self, .avatarUrl)
    }

    private enum CodingKeys: String, CodingKey { case id, nickname, avatarUrl }
}

struct IncomingBind: Decodable, Equatable, Identifiable {
    var id: String
    var requesterNickname: String
    var requesterPhone: String
    var requesterAvatarUrl: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        requesterNickname = c.flex(String.self, .requesterNickname) ?? ""
        requesterPhone = c.flex(String.self, .requesterPhone) ?? ""
        requesterAvatarUrl = c.flex(String.self, .requesterAvatarUrl)
    }

    private enum CodingKeys: String, CodingKey {
        case id, requesterNickname, requesterPhone, requesterAvatarUrl
    }
}

struct OutgoingBind: Decodable, Equatable, Identifiable {
    var id: String
    var targetNickname: String
    var targetPhone: String
    var targetAvatarUrl: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        targetNickname = c.flex(String.self, .targetNickname) ?? ""
        targetPhone = c.flex(String.self, .targetPhone) ?? ""
        targetAvatarUrl = c.flex(String.self, .targetAvatarUrl)
    }

    private enum CodingKeys: String, CodingKey {
        case id, targetNickname, targetPhone, targetAvatarUrl
    }
}

enum RelationshipMessage {
    static let limit = 300
    // Swift Character 按用户可见字素计数，保留组合 emoji。
    static func clamped(_ text: String) -> String { String(text.prefix(limit)) }
    static func isValid(_ text: String) -> Bool { text.count <= limit }
}

struct UnbindingRequest: Decodable, Equatable, Identifiable {
    var id: String
    var requestedBy: String?
    var status: String
    var reason: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        requestedBy = c.flex(String.self, .requestedBy)
        status = c.flex(String.self, .status) ?? "pending"
        reason = c.flex(String.self, .reason)
    }

    private enum CodingKeys: String, CodingKey { case id, requestedBy, status, reason }
}

struct MediaAssetPart: Decodable, Equatable, Identifiable {
    var id: String
    var type: String
    var assetId: String
    var thumbnailAssetId: String?
    var sortOrder: Int
    var url: String
    var thumbnailUrl: String?

    var previewURL: String? {
        let thumb = thumbnailUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !thumb.isEmpty { return thumb }
        return type == "video" || url.isEmpty ? nil : url
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        type = c.flex(String.self, .type) ?? "image"
        assetId = c.flex(String.self, .assetId) ?? ""
        thumbnailAssetId = c.flex(String.self, .thumbnailAssetId)
        sortOrder = c.flex(Int.self, .sortOrder) ?? 0
        url = c.flex(String.self, .url) ?? ""
        thumbnailUrl = c.flex(String.self, .thumbnailUrl)
    }

    private enum CodingKeys: String, CodingKey {
        case id, type, assetId, thumbnailAssetId, sortOrder, url, thumbnailUrl
    }

    init(
        id: String,
        type: String,
        assetId: String,
        thumbnailAssetId: String? = nil,
        sortOrder: Int,
        url: String,
        thumbnailUrl: String? = nil
    ) {
        self.id = id
        self.type = type
        self.assetId = assetId
        self.thumbnailAssetId = thumbnailAssetId
        self.sortOrder = sortOrder
        self.url = url
        self.thumbnailUrl = thumbnailUrl
    }
}

struct MediaItem: Decodable, Equatable, Identifiable {
    var id: String
    var caption: String
    var mediaDate: String
    var uploaderId: String?
    var createdAt: String
    var assets: [MediaAssetPart]
    // 列表允许降级展示；全量编辑必须基于完整快照，不能把解码失败当作用户删除。
    private(set) var hasCompleteAssetList: Bool
    /// upload=手动添加；outing=去哪玩邀约来源（双方均可编辑）
    var origin: String = "upload"
    var outingMeetAt: String = ""
    var outingCompletedAt: String = ""

    var cover: MediaAssetPart? {
        assets.min { $0.sortOrder < $1.sortOrder }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        caption = c.flex(String.self, .caption) ?? ""
        mediaDate = c.flex(String.self, .mediaDate) ?? ""
        uploaderId = c.flex(String.self, .uploaderId)
        createdAt = c.flex(String.self, .createdAt) ?? ""
        let parts = c.flex([MediaAssetPart].self, .assets)
        assets = parts ?? []
        hasCompleteAssetList = parts != nil && assets.allSatisfy { !$0.id.isEmpty && !$0.assetId.isEmpty }
            && Set(assets.map(\.id)).count == assets.count
        origin = c.flex(String.self, .origin) ?? "upload"
        outingMeetAt = c.flex(String.self, .outingMeetAt) ?? ""
        outingCompletedAt = c.flex(String.self, .outingCompletedAt) ?? ""
    }

    private enum CodingKeys: String, CodingKey {
        case id, caption, mediaDate, uploaderId, createdAt, assets
        case origin, outingMeetAt, outingCompletedAt
    }

    func previewCopy(caption: String, mediaDate: String, assets: [MediaAssetPart]) -> MediaItem {
        var copy = self
        copy.caption = caption
        copy.mediaDate = mediaDate
        copy.assets = assets
        copy.hasCompleteAssetList = true
        return copy
    }
}

struct SameDayMediaHint: Decodable, Identifiable, Equatable {
    var id: String
    var caption: String
}

struct SameDayMediaPage: Decodable {
    var items: [SameDayMediaHint]
}

struct Countdown: Decodable, Equatable {
    var days: Int
    var nextDate: String?
    var reached: Bool

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = c.flex(Int.self, .days) ?? 0
        nextDate = c.flex(String.self, .nextDate)
        reached = c.flex(Bool.self, .reached) ?? false
    }

    private enum CodingKeys: String, CodingKey { case days, nextDate, reached }
}

struct Anniversary: Decodable, Equatable, Identifiable {
    var id: String
    var title: String
    var date: String
    var type: String
    var coverAssetId: String?
    var countdown: Countdown?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        title = c.flex(String.self, .title) ?? ""
        date = c.flex(String.self, .date) ?? ""
        type = c.flex(String.self, .type) ?? "yearly"
        coverAssetId = c.flex(String.self, .coverAssetId)
        countdown = try? c.decode(Countdown.self, forKey: .countdown)
    }

    private enum CodingKeys: String, CodingKey { case id, title, date, type, coverAssetId, countdown }
}

struct Letter: Decodable, Equatable, Identifiable {
    var id: String
    var senderId: String
    var senderNickname: String
    var title: String
    var content: String?
    var summary: String?
    var type: String
    var unlockAt: String?
    var unlockOnPartnerBind: Bool
    var isUnlocked: Bool
    var isOpened: Bool
    var deliveryStatus: String?
    var createdAt: String

    func isSealed(for viewerId: String?) -> Bool {
        guard let viewerId else { return false }
        return senderId != viewerId && isUnlocked && !isOpened
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        senderId = c.flex(String.self, .senderId) ?? ""
        senderNickname = c.flex(String.self, .senderNickname) ?? ""
        title = c.flex(String.self, .title) ?? ""
        content = c.flex(String.self, .content)
        summary = c.flex(String.self, .summary)
        type = c.flex(String.self, .type) ?? "instant"
        unlockAt = c.flex(String.self, .unlockAt)
        unlockOnPartnerBind = c.flex(Bool.self, .unlockOnPartnerBind) ?? false
        isUnlocked = c.flex(Bool.self, .isUnlocked) ?? false
        isOpened = c.flex(Bool.self, .isOpened) ?? true
        deliveryStatus = c.flex(String.self, .deliveryStatus)
        createdAt = c.flex(String.self, .createdAt) ?? ""
    }

    private enum CodingKeys: String, CodingKey {
        case id, senderId, senderNickname, title, content, summary, type, unlockAt
        case unlockOnPartnerBind, isUnlocked, isOpened, deliveryStatus, createdAt
    }
}

struct PendingOutingMemory: Decodable, Equatable, Identifiable {
    var id: String
    var mediaItemId: String
    var placeId: String = ""
    var placeName: String
    var blurb: String = ""
    var note: String = ""
    var area: String = ""
    var address: String = ""
    var city: String = "南京"
    var caption: String
    var mediaDate: String
    var meetAt: String?
    var imageUrl: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        mediaItemId = c.flex(String.self, .mediaItemId) ?? ""
        placeId = c.flex(String.self, .placeId) ?? ""
        placeName = c.flex(String.self, .placeName) ?? ""
        blurb = c.flex(String.self, .blurb) ?? ""
        note = c.flex(String.self, .note) ?? ""
        area = c.flex(String.self, .area) ?? ""
        address = c.flex(String.self, .address) ?? ""
        city = c.flex(String.self, .city) ?? "南京"
        caption = c.flex(String.self, .caption) ?? ""
        mediaDate = c.flex(String.self, .mediaDate) ?? ""
        meetAt = c.flex(String.self, .meetAt)
        imageUrl = c.flex(String.self, .imageUrl)
    }

    private enum CodingKeys: String, CodingKey {
        case id, mediaItemId, placeId, placeName, blurb, note, area, address, city
        case caption, mediaDate, meetAt, imageUrl
    }
}

struct PendingOutingList: Decodable {
    var items: [PendingOutingMemory]?
}

struct OutingCompleteResult: Decodable {
    var ok: Bool = true
    var mediaItemId: String = ""
    var placeId: String = ""
    var placeName: String = ""
    var city: String = ""
    var area: String = ""
    var address: String = ""
    var favorited: Bool = false

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ok = c.flex(Bool.self, .ok) ?? true
        mediaItemId = c.flex(String.self, .mediaItemId) ?? ""
        placeId = c.flex(String.self, .placeId) ?? ""
        placeName = c.flex(String.self, .placeName) ?? ""
        city = c.flex(String.self, .city) ?? ""
        area = c.flex(String.self, .area) ?? ""
        address = c.flex(String.self, .address) ?? ""
        favorited = c.flex(Bool.self, .favorited) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case ok, mediaItemId, placeId, placeName, city, area, address, favorited
    }
}

struct ItemPage<T: Decodable>: Decodable {
    var items: [T]
    var nextCursor: String?
}

struct MediaYearsResponse: Decodable {
    var years: [Int]?
}

struct UnreadSummary: Decodable {
    var count: Int?
    var hasUnread: Bool?
}

struct MediaUnreadPage: Decodable {
    var items: [MediaItem]?
    var nextCursor: String?
    var count: Int?
}

struct SignedURL: Decodable { var url: String }

struct UploadGrant: Decodable {
    var assetId: String
    var provider: String
    var uploadToken: String
    var uploadUrl: String
    var objectKey: String
    var uploadFields: [String: String]?
}

struct AcceptBindResponse: Decodable {
    var coupleLinkId: String?
    var loverSpaceId: String?
    var needsTogetherDate: Bool?
}

struct MeUserResponse: Decodable { var user: User }

struct CreateAssetBody: Encodable {
    var type: String
    var assetId: String
    var thumbnailAssetId: String?
}

struct CreateMediaBody: Encodable {
    var caption: String
    var mediaDate: String
    var assets: [CreateAssetBody]
}

struct AssetOrderBody: Encodable {
    var partId: String?
    var type: String?
    var assetId: String?
    var thumbnailAssetId: String?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(partId, forKey: .partId)
        try c.encodeIfPresent(type, forKey: .type)
        try c.encodeIfPresent(assetId, forKey: .assetId)
        try c.encodeIfPresent(thumbnailAssetId, forKey: .thumbnailAssetId)
    }

    private enum CodingKeys: String, CodingKey { case partId, type, assetId, thumbnailAssetId }
}

struct UpdateMediaBody: Encodable {
    var caption: String?
    var mediaDate: String?
    var assetOrder: [AssetOrderBody]?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(caption, forKey: .caption)
        try c.encodeIfPresent(mediaDate, forKey: .mediaDate)
        try c.encodeIfPresent(assetOrder, forKey: .assetOrder)
    }

    private enum CodingKeys: String, CodingKey { case caption, mediaDate, assetOrder }
}

struct AnniversaryBody: Encodable {
    var title: String
    var date: String
    var type: String
}

struct LetterBody: Encodable {
    var title: String
    var content: String
    var type: String
    var unlockAt: String?
    var unlockOnPartnerBind: Bool

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(title, forKey: .title)
        try c.encode(content, forKey: .content)
        try c.encode(type, forKey: .type)
        try c.encodeIfPresent(unlockAt, forKey: .unlockAt)
        try c.encode(unlockOnPartnerBind, forKey: .unlockOnPartnerBind)
    }

    private enum CodingKeys: String, CodingKey {
        case title, content, type, unlockAt, unlockOnPartnerBind
    }
}

struct CoupleLinkBody: Encodable {
    var name: String?
    var togetherDate: String?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(togetherDate, forKey: .togetherDate)
    }

    private enum CodingKeys: String, CodingKey { case name, togetherDate }
}

struct PatchMeBody: Encodable {
    var avatarAssetId: String?
    var coupleCoverAssetId: String?
    var clearCoupleCover: Bool?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(avatarAssetId, forKey: .avatarAssetId)
        try c.encodeIfPresent(coupleCoverAssetId, forKey: .coupleCoverAssetId)
        if clearCoupleCover == true { try c.encode(true, forKey: .clearCoupleCover) }
    }

    private enum CodingKeys: String, CodingKey { case avatarAssetId, coupleCoverAssetId, clearCoupleCover }
}

struct SignBody: Encodable { var variant: String }
struct TokenBody: Encodable {
    var fileName: String
    var mimeType: String
    var sizeBytes: Int
    var purpose: String
}
struct AssetComplete: Encodable { var assetId: String }
struct UnbindBody: Encodable {
    var reason: String?

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmed, !trimmed.isEmpty { try c.encode(trimmed, forKey: .reason) }
    }

    private enum CodingKeys: String, CodingKey { case reason }
}

enum LetterAttention {
    static func needsAttention(unreadCount: Int, letters: [Letter], viewerId: String?) -> Bool {
        unreadCount > 0 || letters.contains { $0.isSealed(for: viewerId) }
    }
}

struct PickedMedia: Identifiable, Sendable {
    var id = UUID()
    var payload: MediaPayload
    var filename: String
    var mime: String
    var isVideo: Bool
    var thumbnailJPEG: Data?
    // 仅供本地编辑使用，不参与上传合同。
    var sourceIdentifier: String? = nil
    var contentDigest: String? = nil
    /// 相册原文件摘要。压缩后的落盘摘要可能变化，判重优先用这份。
    var sourceDigest: String? = nil
    var takenAt: Date? = nil
    /// 文件、预览和摘要都就绪后才能保存或写入草稿。
    var ready = true

    static func placeholder(identifier: String?, isVideo: Bool) -> PickedMedia {
        PickedMedia(
            payload: .bytes(Data()),
            filename: isVideo ? "clip.mp4" : "photo.jpg",
            mime: isVideo ? "video/mp4" : "image/jpeg",
            isVideo: isVideo,
            sourceIdentifier: identifier,
            ready: false
        )
    }

    var selectionKey: String {
        if let sourceIdentifier, !sourceIdentifier.isEmpty { return "asset:\(sourceIdentifier)" }
        if let contentDigest { return "content:\(contentDigest)" }
        return "local:\(id)"
    }

    /// 同一张图再次从相册选出时，草稿里可能只剩内容摘要，新选项则带着相册编号。
    func matchesSelection(of other: PickedMedia) -> Bool {
        if let sourceIdentifier, !sourceIdentifier.isEmpty,
           let otherSource = other.sourceIdentifier, !otherSource.isEmpty,
           sourceIdentifier == otherSource {
            return true
        }
        if let contentDigest, !contentDigest.isEmpty,
           let otherDigest = other.contentDigest, !otherDigest.isEmpty,
           contentDigest == otherDigest {
            return true
        }
        if let sourceDigest, !sourceDigest.isEmpty,
           let otherSourceDigest = other.sourceDigest, !otherSourceDigest.isEmpty,
           sourceDigest == otherSourceDigest {
            return true
        }
        if let sourceDigest, !sourceDigest.isEmpty,
           let otherDigest = other.contentDigest, !otherDigest.isEmpty,
           sourceDigest == otherDigest {
            return true
        }
        if let contentDigest, !contentDigest.isEmpty,
           let otherSourceDigest = other.sourceDigest, !otherSourceDigest.isEmpty,
           contentDigest == otherSourceDigest {
            return true
        }
        // 相册每次导出的文件字节可能变化，预览图由同一套解码生成，可用来兜住第一张漏检。
        if let thumbnailJPEG, !thumbnailJPEG.isEmpty,
           let otherThumb = other.thumbnailJPEG, !otherThumb.isEmpty,
           thumbnailJPEG == otherThumb {
            return true
        }
        return false
    }
}

/// 首次导入才预填，用户主动选择过日期后不再自动覆盖。
struct MediaDatePrefill {
    var manuallyEdited = false
    private(set) var consumed = false

    mutating func consume(takenAt: Date?, now: Date = Date()) -> Date? {
        guard !consumed else { return nil }
        consumed = true
        guard !manuallyEdited else { return nil }
        let lower = Calendar.localGregorian.date(from: DateComponents(year: 1970, month: 1, day: 1)) ?? .distantPast
        return min(max(takenAt ?? now, lower), now)
    }
}

func localMidnightISO(_ day: String) -> String {
    let seconds = TimeZone.current.secondsFromGMT()
    let sign = seconds >= 0 ? "+" : "-"
    let absSeconds = abs(seconds)
    let hours = absSeconds / 3600
    let minutes = (absSeconds % 3600) / 60
    return String(format: "%@T00:00:00%@%02d:%02d", day, sign, hours, minutes)
}

func waitingDaysSinceRegistration(_ createdAt: String?) -> Int {
    let raw = createdAt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard raw.count >= 10 else { return 1 }
    let part = String(raw.prefix(10))
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd"
    guard let start = formatter.date(from: part) else { return 1 }
    let days = Calendar.current.dateComponents([.day], from: start, to: Date()).day ?? 0
    return max(days + 1, 1)
}

extension Calendar {
    static var localGregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }
}

func dayString(_ date: Date) -> String {
    let parts = Calendar.localGregorian.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year ?? 2000, parts.month ?? 1, parts.day ?? 1)
}
