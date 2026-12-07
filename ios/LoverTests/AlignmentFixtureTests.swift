import Foundation
import XCTest
@testable import Lover

/// 跨端对齐 fixture 测试：以安卓用户可见行为为基准，证明 iOS 关键语义一致。
/// 参考：MainScreen.kt 信封角标兜底、AssetUploader.kt 上传文案、
/// AppRepository.addMediaBatch 不重复创建、ApiService.unfavoriteOutingPlace。
/// 本轮只要求编译通过（build-for-testing）；运行待模拟器 runtime 就绪。
@MainActor
final class AlignmentFixtureTests: XCTestCase {
    override func tearDown() {
        FixtureURLProtocol.handler = nil
        super.tearDown()
    }

    // MARK: - 信封角标：API 计数 + 本地未拆兜底（对齐安卓 lettersUnread）

    func testLetterBadgeFallsBackToLocalSealedList() throws {
        let letters = try decodeLetters("""
        [
          {"id":"l1","senderId":"partner","title":"给你","type":"instant","isUnlocked":true,"isOpened":false,"createdAt":"2026-12-01"},
          {"id":"l2","senderId":"me","title":"寄出","type":"instant","isUnlocked":true,"isOpened":false,"createdAt":"2026-12-01"},
          {"id":"l3","senderId":"partner","title":"胶囊","type":"capsule","isUnlocked":false,"isOpened":false,"createdAt":"2026-12-01"}
        ]
        """)
        // 摘要未刷新（count=0）时，收到的未拆信仍点亮红点。
        XCTAssertTrue(lettersNeedAttention(letterUnread: 0, letters: letters, viewerId: "me"))
        // 自己寄出的未拆信不计入。
        XCTAssertFalse(lettersNeedAttention(letterUnread: 0, letters: [letters[1]], viewerId: "me"))
        // 未解锁胶囊不计入。
        XCTAssertFalse(lettersNeedAttention(letterUnread: 0, letters: [letters[2]], viewerId: "me"))
        // 摘要计数优先。
        XCTAssertTrue(lettersNeedAttention(letterUnread: 1, letters: [], viewerId: "me"))
        // 无查看者时不点亮。
        XCTAssertFalse(lettersNeedAttention(letterUnread: 0, letters: letters, viewerId: nil))
    }

    /// 与 MainShellView.lettersNeedAttention 相同的判定式。
    private func lettersNeedAttention(letterUnread: Int, letters: [Letter], viewerId: String?) -> Bool {
        if letterUnread > 0 { return true }
        return letters.contains { $0.isSealed(for: viewerId) }
    }

    private func decodeLetters(_ json: String) throws -> [Letter] {
        try JSONDecoder().decode([Letter].self, from: Data(json.utf8))
    }

    // MARK: - 上传错误文案：按图片/视频区分（对齐安卓 AssetUploader.uploadError）

    func testUploadError413Message() {
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 413, data: Data(), isVideo: false),
            "上传被拒绝（413）：文件过大。若走服务器中转请把 Nginx client_max_body_size 调到 300m；也可压缩后再试"
        )
    }

    func testUploadSizeErrorSplitsImageAndVideo() {
        let body = Data(#"{"error":"file size exceeds fsize limit"}"#.utf8)
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 400, data: body, isVideo: false),
            "图片大小校验失败，请重试或换一张图片"
        )
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 400, data: body, isVideo: true),
            "视频大小校验失败，请重试或换一段较短视频"
        )
    }

    func testUploadMimeErrorSplitsImageAndVideo() {
        let body = Data(#"{"error":{"message":"mime type not allowed"}}"#.utf8)
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 400, data: body, isVideo: false),
            "图片格式校验未通过，请换一张 JPG/PNG 照片后再试"
        )
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 400, data: body, isVideo: true),
            "不支持该视频格式，请转换为常见 MP4 后再试"
        )
    }

    func testUploadUnknownErrorFallsBackToStatus() {
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 500, data: Data("oops".utf8), isVideo: false),
            "媒体上传失败（500）"
        )
        XCTAssertEqual(
            APIClient.uploadErrorMessage(status: 400, data: Data(#"{"message":"自定义错误"}"#.utf8), isVideo: false),
            "自定义错误"
        )
    }

    // MARK: - 上传失败不重复创建（对齐安卓 addMediaBatch：全部上传成功才 createMedia）

    func testUploadFailureNeverCreatesMediaAndRemovesCard() async throws {
        let session = FixtureSessionStub(accessTokens: ["access"])
        var requests: [URLRequest] = []
        var uploadCalls = 0
        let lock = NSLock()
        FixtureURLProtocol.handler = { request in
            lock.withLock { requests.append(request) }
            let path = request.url?.path ?? ""
            func json(_ status: Int, _ body: String) -> (HTTPURLResponse, Data) {
                (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            switch path {
            case "/api/media-assets/token":
                return json(200, #"{"assetId":"asset","provider":"local","uploadToken":"t","uploadUrl":"https://lover.test/upload-direct","objectKey":"k"}"#)
            case "/upload-direct":
                let call = lock.withLock { () -> Int in uploadCalls += 1; return uploadCalls }
                if call == 2 {
                    return json(400, #"{"error":"file size exceeds fsize limit"}"#)
                }
                return json(200, "{}")
            case "/api/media-assets/complete":
                return json(200, #"{"ok":true}"#)
            default:
                return json(500, #"{"message":"不应到达"}"#)
            }
        }
        let repository = AppRepository(api: makeClient(session: session))
        let picks = [
            PickedMedia(data: Data([0x01]), filename: "a.jpg", mime: "image/jpeg", isVideo: false, thumbnailJPEG: nil),
            PickedMedia(data: Data([0x02]), filename: "b.jpg", mime: "image/jpeg", isVideo: false, thumbnailJPEG: nil),
        ]
        repository.enqueueMedia(picks: picks, caption: "你好", date: "2026-12-07")
        XCTAssertEqual(repository.pendingMediaUploads.count, 1)
        let jobId = repository.pendingMediaUploads[0].id
        await repository.mediaUploadTasks[jobId]?.value

        // 失败后上传卡被移除，错误文案按图片区分。
        XCTAssertTrue(repository.pendingMediaUploads.isEmpty)
        XCTAssertEqual(repository.notices.current?.isError, true)
        XCTAssertEqual(repository.notices.current?.text, "图片大小校验失败，请重试或换一张图片")
        // 第二个文件失败后 createMedia 从未发出，不会重复创建时光。
        let captured = lock.withLock { requests }
        XCTAssertEqual(lock.withLock { uploadCalls }, 2)
        XCTAssertFalse(captured.contains { $0.url?.path == "/api/media" && $0.httpMethod == "POST" })
    }

    // MARK: - 收藏合同：真实发出 DELETE（对齐安卓 ApiService.unfavoriteOutingPlace）

    func testUnfavoriteSendsDelete() async throws {
        let session = FixtureSessionStub(accessTokens: ["access"])
        var requests: [URLRequest] = []
        let lock = NSLock()
        FixtureURLProtocol.handler = { request in
            lock.withLock { requests.append(request) }
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(#"{"ok":true}"#.utf8))
        }
        try await makeClient(session: session).unfavoriteOutingPlace(placeId: "place-1")
        let captured = lock.withLock { requests }
        XCTAssertEqual(captured.map(\.httpMethod), ["DELETE"])
        XCTAssertEqual(captured.map(\.url?.path), ["/api/outings/favorite-places/place-1"])
    }

    func testFavoriteSendsPost() async throws {
        let session = FixtureSessionStub(accessTokens: ["access"])
        var requests: [URLRequest] = []
        let lock = NSLock()
        FixtureURLProtocol.handler = { request in
            lock.withLock { requests.append(request) }
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(#"{"ok":true}"#.utf8))
        }
        try await makeClient(session: session).favoriteOutingPlace(placeId: "place-1")
        let captured = lock.withLock { requests }
        XCTAssertEqual(captured.map(\.httpMethod), ["POST"])
        XCTAssertEqual(captured.map(\.url?.path), ["/api/outings/favorite-places"])
    }

    private func makeClient(session: FixtureSessionStub) -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FixtureURLProtocol.self]
        return APIClient(
            sessionStore: session,
            urlSession: URLSession(configuration: configuration),
            baseURL: URL(string: "https://lover.test/")!
        )
    }
}

@MainActor
private final class FixtureSessionStub: SessionStoring {
    private var accessTokens: [String?]
    private var accessReadIndex = 0
    var refreshToken: String?
    private(set) var didClear = false

    init(accessTokens: [String?], refreshToken: String? = "refresh-token") {
        self.accessTokens = accessTokens
        self.refreshToken = refreshToken
    }

    var accessToken: String? {
        let index = min(accessReadIndex, accessTokens.count - 1)
        accessReadIndex += 1
        return accessTokens[index]
    }

    func saveTokens(access: String, refresh: String, holdSession: Bool) {
        accessTokens = [access]
        accessReadIndex = 0
        refreshToken = refresh
    }

    func clearSession() {
        didClear = true
    }
}

private final class FixtureURLProtocol: URLProtocol, @unchecked Sendable {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}