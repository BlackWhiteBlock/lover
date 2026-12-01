import Foundation

struct User: Codable, Equatable {
    var id: String = ""
    var phone: String = ""
    var nickname: String = "我"
    var avatarUrl: String?
    var coupleCoverUrl: String?
    var gender: String?
    var birthday: String?
    var profileCompleted: Bool = false
    var personalSpaceId: String?
    var createdAt: String?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flex(String.self, .id) ?? ""
        phone = c.flex(String.self, .phone) ?? ""
        nickname = c.flex(String.self, .nickname) ?? "我"
        avatarUrl = c.flex(String.self, .avatarUrl)
        coupleCoverUrl = c.flex(String.self, .coupleCoverUrl)
        gender = c.flex(String.self, .gender)
        birthday = c.flex(String.self, .birthday)
        profileCompleted = c.flex(Bool.self, .profileCompleted) ?? false
        personalSpaceId = c.flex(String.self, .personalSpaceId)
        createdAt = c.flex(String.self, .createdAt)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(phone, forKey: .phone)
        try c.encode(nickname, forKey: .nickname)
        try c.encodeIfPresent(avatarUrl, forKey: .avatarUrl)
        try c.encodeIfPresent(coupleCoverUrl, forKey: .coupleCoverUrl)
        try c.encodeIfPresent(gender, forKey: .gender)
        try c.encodeIfPresent(birthday, forKey: .birthday)
        try c.encode(profileCompleted, forKey: .profileCompleted)
        try c.encodeIfPresent(personalSpaceId, forKey: .personalSpaceId)
        try c.encodeIfPresent(createdAt, forKey: .createdAt)
    }

    private enum CodingKeys: String, CodingKey {
        case id, phone, nickname, avatarUrl, coupleCoverUrl, gender, birthday
        case profileCompleted, personalSpaceId, createdAt
    }
}

struct MeResponse: Decodable {
    var user: User
    var personalSpaceId: String?
    var loverSpaceId: String?
    var activeSpaceId: String?
    var profileCompleted: Bool
    var linked: Bool

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = (try? c.decode(User.self, forKey: .user)) ?? User()
        personalSpaceId = c.flex(String.self, .personalSpaceId)
        loverSpaceId = c.flex(String.self, .loverSpaceId)
        activeSpaceId = c.flex(String.self, .activeSpaceId)
        profileCompleted = c.flex(Bool.self, .profileCompleted) ?? user.profileCompleted
        linked = c.flex(Bool.self, .linked) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case user, personalSpaceId, loverSpaceId, activeSpaceId, profileCompleted, linked
    }
}

struct AuthResponse: Decodable {
    var user: User
    var accessToken: String
    var refreshToken: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = (try? c.decode(User.self, forKey: .user)) ?? User()
        accessToken = try c.decode(String.self, forKey: .accessToken)
        refreshToken = try c.decode(String.self, forKey: .refreshToken)
    }

    private enum CodingKeys: String, CodingKey {
        case user, accessToken, refreshToken
    }
}

struct PnvsSdkInfo: Decodable {
    var enabled: Bool
    var secretInfo: String

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? false
        secretInfo = (try? c.decode(String.self, forKey: .secretInfo)) ?? ""
    }

    private enum CodingKeys: String, CodingKey {
        case enabled, secretInfo
    }
}

struct TokenResponse: Decodable {
    var accessToken: String
    var refreshToken: String
}

struct SendSmsResponse: Decodable {
    var ok: Bool?
    var cooldownSeconds: Int?
    var devCode: String?
}

struct OnboardingResponse: Decodable {
    var user: User
    var personalSpaceId: String
    var spaceName: String?

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = (try? c.decode(User.self, forKey: .user)) ?? User()
        personalSpaceId = try c.decode(String.self, forKey: .personalSpaceId)
        spaceName = c.flex(String.self, .spaceName)
    }

    private enum CodingKeys: String, CodingKey {
        case user, personalSpaceId, spaceName
    }
}

struct LovingJourney: Decodable, Equatable {
    var togetherDate: String?
    var days: Int?
    var needsTogetherDate: Bool?
}

struct DailyQuote: Codable, Equatable {
    var text: String
    var author: String?
    var date: String?
}

struct CoupleSpaceSnapshot: Decodable {
    var id: String?
    var name: String?
    var togetherDate: String?
    var linked: Bool?
    var coupleLinkId: String?
    var personalSpaceId: String?
    var loverSpaceId: String?
    var members: [CoupleMember]?
    var pendingUnbinding: UnbindingRequest?
    var pendingIncomingBinds: [IncomingBind]?
    var pendingOutgoingBind: OutgoingBind?
}

struct BootstrapResponse: Decodable {
    var space: CoupleSpaceSnapshot?
    var lovingJourney: LovingJourney?
    var recentMedia: [MediaItem]?
    var dailyQuote: DailyQuote?
    var linked: Bool?
    var coupleLinkId: String?
}

struct PendingBindsResponse: Decodable {
    var incoming: [IncomingBind]?
    var outgoing: [OutgoingBind]?
}

struct UserLookupResponse: Decodable {
    var found: Bool
    var selfUser: Bool
    var nickname: String?
    var avatarUrl: String?

    private enum CodingKeys: String, CodingKey {
        case found, nickname, avatarUrl
        case selfUser = "self"
    }
}

struct DiscardJSON: Decodable {}

struct ApiErrorEnvelope: Decodable {
    var error: ApiErrorBody
}

struct ApiErrorBody: Decodable {
    var code: String
    var message: String
}

struct SessionDisk: Codable {
    var user: User?
    var activeSpaceId: String?
    var personalSpaceId: String?
    var loverSpaceId: String?
    var profileCompleted: Bool = false
    var linked: Bool = false
    var coupleLinkId: String?
    var lovingDays: Int?
    var needsTogetherDate: Bool = false
    var dailyQuote: DailyQuote?
    var coupleThemeRevealShownLinkId: String?
}

extension KeyedDecodingContainer {
    func flex<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        try? decodeIfPresent(T.self, forKey: key)
    }
}
