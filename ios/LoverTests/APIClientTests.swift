import Foundation
import XCTest
@testable import Lover

@MainActor
final class APIClientTests: XCTestCase {
    override func tearDown() {
        URLProtocolStub.handler = nil
        URLProtocolStub.beforeResponse = nil
        super.tearDown()
    }

    func testSendJSONRetriesWithNewTokenWithoutRefreshing() async throws {
        let session = SessionStub(accessTokens: ["old-access", "new-access", "new-access"])
        var requests: [URLRequest] = []
        let lock = NSLock()
        URLProtocolStub.handler = { request in
            lock.withLock { requests.append(request) }
            let status = lock.withLock { requests.count == 1 ? 401 : 204 }
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data())
        }

        let client = makeClient(session: session)
        try await client.cancelOuting(id: "outing-1")

        let captured = lock.withLock { requests }
        XCTAssertEqual(captured.map(\.url?.path), ["/api/outings/outing-1/cancel", "/api/outings/outing-1/cancel"])
        XCTAssertEqual(captured.map { $0.value(forHTTPHeaderField: "Authorization") }, ["Bearer old-access", "Bearer new-access"])
        XCTAssertFalse(session.didClear)
    }

    func testEmptyResponseOnlyAllowedForDiscardBody() async throws {
        for status in [200, 204] {
            URLProtocolStub.handler = { request in
                (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data())
            }
            let client = makeClient(session: SessionStub(accessTokens: ["access"]))
            try await client.cancelOuting(id: "outing")
            do {
                _ = try await client.signAsset(id: "asset", variant: "thumb")
                XCTFail("有返回模型的接口不能接受空响应")
            } catch {
                XCTAssertEqual((error as? BackendError)?.code, "EMPTY_RESPONSE")
            }
        }
    }

    func testSignAssetStillDecodesJSON() async throws {
        URLProtocolStub.handler = { request in
            (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
             Data(#"{"url":"https://lover.test/cover"}"#.utf8))
        }
        let client = makeClient(session: SessionStub(accessTokens: ["access"]))
        let signed = try await client.signAsset(id: "asset", variant: "thumb")
        XCTAssertEqual(signed.url, "https://lover.test/cover")
    }

    func testFileUploadPreservesLocalContractAndPropagatesFailure() async throws {
        let client = makeClient(session: SessionStub(accessTokens: ["access"]))
        let grant = UploadGrant(assetId: "asset", provider: "local", uploadToken: "upload",
                                uploadUrl: "https://lover.test/upload", objectKey: "object")
        let file = try LocalMediaFile(image: Data(repeating: 21, count: 640_000))
        URLProtocolStub.handler = { request in
            XCTAssertEqual(request.url?.path, "/upload")
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer upload")
            XCTAssertTrue(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
            return (HTTPURLResponse(url: request.url!, statusCode: 400, httpVersion: nil, headerFields: nil)!,
                    Data(#"{"error":"file size exceeds limit"}"#.utf8))
        }
        do {
            try await client.upload(grant: grant, data: .file(file), fileName: "photo.jpg", mime: "image/jpeg") { _ in }
            XCTFail("上传错误未上抛")
        } catch {
            XCTAssertEqual((error as? BackendError)?.message, "图片大小校验失败，请重试或换一张图片")
        }
    }

    func testRefreshCannotWriteAfterSessionChanged() async throws {
        let session = SessionStub(accessTokens: ["a"], refreshToken: "refresh-a")
        URLProtocolStub.beforeResponse = { request in
            if request.url?.path == "/api/auth/refresh" {
                session.generation = UUID()
                session.saveTokens(access: "b", refresh: "refresh-b", holdSession: false)
            }
        }
        URLProtocolStub.handler = { request in
            let refresh = request.url?.path == "/api/auth/refresh"
            let body = refresh ? Data(#"{"accessToken":"late","refreshToken":"late"}"#.utf8) : Data()
            return (HTTPURLResponse(url: request.url!, statusCode: refresh ? 200 : 401, httpVersion: nil, headerFields: nil)!, body)
        }
        do {
            try await makeClient(session: session).cancelOuting(id: "outing")
            XCTFail("旧请求不能继续重试")
        } catch is CancellationError {}
        XCTAssertEqual(session.accessToken, "b")
        XCTAssertEqual(session.refreshToken, "refresh-b")
        XCTAssertFalse(session.didClear)
    }

    func testRefreshingYearClearsOldPaginationAndAcceptsNextPage() async throws {
        let repository = AppRepository(api: makeClient(session: SessionStub(accessTokens: ["access"])))
        repository.session.accessToken = "access"
        repository.loadingMore = true
        repository.mediaCursor = "old"
        repository.mediaHasMore = true
        URLProtocolStub.handler = { request in
            let next = request.url?.query?.contains("cursor=next") == true
            let json = next ? #"{"items":[{"id":"b","assets":[]}]}"#
                            : #"{"items":[{"id":"a","assets":[]}],"nextCursor":"next"}"#
            return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(json.utf8))
        }
        await repository.refreshMedia(year: 2026)
        XCTAssertFalse(repository.loadingMore)
        XCTAssertEqual(repository.mediaCursor, "next")
        await repository.loadMoreMedia()
        XCTAssertEqual(Set(repository.session.media.map(\.id)), ["a", "b"])
        XCTAssertFalse(repository.mediaHasMore)
    }

    func testRefreshClientErrorClearsSession() async {
        let session = SessionStub(accessTokens: ["expired-access"], refreshToken: "invalid-refresh")
        URLProtocolStub.handler = { request in
            return (HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!, Data())
        }

        do {
            try await makeClient(session: session).cancelOuting(id: "outing-1")
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertTrue(session.didClear)
        }
    }

    func testRetryAfterRefreshKeepsSession() async {
        let session = SessionStub(accessTokens: ["expired-access"], refreshToken: "valid-refresh")
        URLProtocolStub.handler = { request in
            if request.url?.path == "/api/auth/refresh" {
                let body = Data("{\"accessToken\":\"new-access\",\"refreshToken\":\"new-refresh\"}".utf8)
                return (HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, body)
            }
            return (HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!, Data())
        }

        do {
            try await makeClient(session: session).cancelOuting(id: "outing-1")
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertFalse(session.didClear)
            XCTAssertEqual(session.refreshToken, "new-refresh")
        }
    }

    func testRefreshServerErrorKeepsSession() async {
        let session = SessionStub(accessTokens: ["expired-access"], refreshToken: "valid-refresh")
        URLProtocolStub.handler = { request in
            let status = request.url?.path == "/api/auth/refresh" ? 503 : 401
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, Data())
        }

        do {
            try await makeClient(session: session).cancelOuting(id: "outing-1")
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertFalse(session.didClear)
        }
    }

    func testRefreshNetworkErrorKeepsSession() async {
        let session = SessionStub(accessTokens: ["expired-access"], refreshToken: "valid-refresh")
        URLProtocolStub.handler = { request in
            if request.url?.path == "/api/auth/refresh" {
                throw URLError(.notConnectedToInternet)
            }
            return (HTTPURLResponse(url: request.url!, statusCode: 401, httpVersion: nil, headerFields: nil)!, Data())
        }

        do {
            try await makeClient(session: session).cancelOuting(id: "outing-1")
            XCTFail("Expected request to fail")
        } catch {
            XCTAssertFalse(session.didClear)
            XCTAssertEqual((error as? BackendError)?.code, "NETWORK_ERROR")
        }
    }

    func testRefreshFailureClassification() {
        XCTAssertFalse(APIClient.shouldInvalidateSessionAfterRefresh(status: 400))
        XCTAssertTrue(APIClient.shouldInvalidateSessionAfterRefresh(status: 401))
        XCTAssertTrue(APIClient.shouldInvalidateSessionAfterRefresh(status: 403))
        XCTAssertFalse(APIClient.shouldInvalidateSessionAfterRefresh(status: 429))
        XCTAssertFalse(APIClient.shouldInvalidateSessionAfterRefresh(status: 500))
        XCTAssertFalse(APIClient.shouldInvalidateSessionAfterRefresh(status: 503))
    }

    private func makeClient(session: SessionStub) -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return APIClient(
            sessionStore: session,
            urlSession: URLSession(configuration: configuration),
            baseURL: URL(string: "https://lover.test/")!
        )
    }
}

@MainActor
private final class SessionStub: SessionStoring {
    var generation = UUID()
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
        generation = UUID()
        didClear = true
    }
}

private final class URLProtocolStub: URLProtocol, @unchecked Sendable {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?
    static var beforeResponse: (@MainActor (URLRequest) -> Void)?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            Task { @MainActor in
                Self.beforeResponse?(request)
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
            }
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
