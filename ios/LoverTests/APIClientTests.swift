import Foundation
import XCTest
@testable import Lover

@MainActor
final class APIClientTests: XCTestCase {
    override func tearDown() {
        URLProtocolStub.handler = nil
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

private final class URLProtocolStub: URLProtocol, @unchecked Sendable {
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
