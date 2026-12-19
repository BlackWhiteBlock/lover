import AVFoundation
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers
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
        XCTAssertTrue(LetterAttention.needsAttention(unreadCount: 0, letters: letters, viewerId: "me"))
        // 自己寄出的未拆信不计入。
        XCTAssertFalse(LetterAttention.needsAttention(unreadCount: 0, letters: [letters[1]], viewerId: "me"))
        // 未解锁胶囊不计入。
        XCTAssertFalse(LetterAttention.needsAttention(unreadCount: 0, letters: [letters[2]], viewerId: "me"))
        // 摘要计数优先。
        XCTAssertTrue(LetterAttention.needsAttention(unreadCount: 1, letters: [], viewerId: "me"))
        // 无查看者时不点亮。
        XCTAssertFalse(LetterAttention.needsAttention(unreadCount: 0, letters: letters, viewerId: nil))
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

    func testUploadFailureNeverCreatesMediaAndKeepsCard() async throws {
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
            PickedMedia(payload: .bytes(Data([0x01])), filename: "a.jpg", mime: "image/jpeg", isVideo: false, thumbnailJPEG: nil),
            PickedMedia(payload: .bytes(Data([0x02])), filename: "b.jpg", mime: "image/jpeg", isVideo: false, thumbnailJPEG: nil),
        ]
        repository.enqueueMedia(picks: picks, caption: "你好", date: "2026-12-07")
        XCTAssertEqual(repository.pendingMediaUploads.count, 1)
        let jobId = repository.pendingMediaUploads[0].id
        await repository.mediaUploadTasks[jobId]?.value

        // 失败后卡片留在时光页，可以重试；错误文案按图片区分。
        XCTAssertEqual(repository.pendingMediaUploads.count, 1)
        XCTAssertTrue(repository.pendingMediaUploads[0].failed)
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

    // MARK: - 日期草稿：普通日期及 Outing 日期/时间共用生产状态

    func testDateDraftConfirmsOnlyOnceAndKeepsTime() throws {
        let original = try XCTUnwrap(GalleryFile.parseExifDate("2026:12:01 10:00:00"))
        let picked = try XCTUnwrap(GalleryFile.parseExifDate("2026:12:02 18:35:00"))
        var selection = original
        var draft = DateSelectionDraft()
        draft.begin(selection)
        draft.value = picked
        XCTAssertEqual(selection, original)
        draft.confirm(into: &selection)
        XCTAssertEqual(selection, picked)
        XCTAssertFalse(draft.isActive)
        draft.value = original
        draft.confirm(into: &selection)
        XCTAssertEqual(selection, picked)
    }

    func testDateDraftCancelAndReopenDiscardUnconfirmedChanges() throws {
        let original = try XCTUnwrap(dateFromDay("2026-12-01"))
        var selection = original
        var draft = DateSelectionDraft()
        draft.begin(selection)
        draft.value = original.addingTimeInterval(3600)
        draft.cancel()
        draft.confirm(into: &selection)
        XCTAssertEqual(selection, original)
        draft.begin(selection)
        XCTAssertEqual(draft.value, original)
        XCTAssertTrue(draft.isActive)
    }

    func testDateDraftClampsAtWholeDayBoundaries() throws {
        let lower = try XCTUnwrap(GalleryFile.parseExifDate("2026:12:01 12:00:00"))
        let upper = try XCTUnwrap(GalleryFile.parseExifDate("2026:12:07 12:00:00"))
        var selection = lower.addingTimeInterval(-86400)
        var draft = DateSelectionDraft()
        draft.begin(selection, minDate: lower, maxDate: upper)
        XCTAssertEqual(draft.value, Calendar.current.startOfDay(for: lower))
        draft.value = upper.addingTimeInterval(86400)
        draft.confirm(into: &selection, minDate: lower, maxDate: upper)
        XCTAssertEqual(selection, Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: upper))
    }

    // MARK: - 真实图片/视频元数据与首次预填

    func testImageMetadataUsesExifAndTiffFallback() throws {
        let exif = "2020:06:18 09:30:00"
        let tiff = "2021:05:01 10:20:00"
        XCTAssertEqual(GalleryFile.imageTakenDate(try imageFixture(exif: exif, tiff: tiff)), GalleryFile.parseExifDate(exif))
        XCTAssertEqual(GalleryFile.imageTakenDate(try imageFixture(exif: nil, tiff: tiff)), GalleryFile.parseExifDate(tiff))
        XCTAssertNil(GalleryFile.imageTakenDate(try imageFixture(exif: nil, tiff: nil)))
        XCTAssertNil(GalleryFile.imageTakenDate(Data([0x00])))
        XCTAssertNil(GalleryFile.parseExifDate("not-a-date"))
        XCTAssertNil(GalleryFile.parseExifDate("2026:02:30 10:00:00"))
    }

    func testVideoMetadataAndMissingMetadata() async throws {
        let raw = "2020-06-18T09:30:00+0800"
        let withDate = await GalleryFile.videoMetadata(try await videoFixture(creationDate: raw))
        let expected = try XCTUnwrap(ISO8601DateFormatter().date(from: raw))
        let actual = try XCTUnwrap(withDate.takenAt)
        XCTAssertEqual(actual.timeIntervalSince1970, expected.timeIntervalSince1970, accuracy: 1)
        let withoutDate = await GalleryFile.videoMetadata(try await videoFixture(creationDate: nil))
        XCTAssertNil(withoutDate.takenAt)
    }

    func testPrefillUsesFirstMediaOnlyAndFallsBackToToday() throws {
        let now = try XCTUnwrap(dateFromDay("2026-12-07"))
        let taken = try XCTUnwrap(dateFromDay("2020-06-18"))
        var prefill = MediaDatePrefill()
        XCTAssertEqual(prefill.consume(takenAt: taken, now: now), taken)
        XCTAssertNil(prefill.consume(takenAt: now, now: now))
        XCTAssertTrue(prefill.consumed)
        var missing = MediaDatePrefill()
        XCTAssertEqual(missing.consume(takenAt: nil, now: now), now)
        var future = MediaDatePrefill()
        XCTAssertEqual(future.consume(takenAt: now.addingTimeInterval(86400), now: now), now)
    }

    func testDelayedPrefillNeverOverwritesManualDate() {
        var prefill = MediaDatePrefill()
        prefill.manuallyEdited = true
        XCTAssertNil(prefill.consume(takenAt: Date(timeIntervalSince1970: 100)))
        XCTAssertTrue(prefill.consumed)
        prefill.manuallyEdited = false
        XCTAssertNil(prefill.consume(takenAt: Date()))
    }

    // MARK: - 批内/跨批去重、上限、稳定排序

    func testMediaMergingDeduplicatesAssetAndDigestInFirstSelectionOrder() {
        let first = pick(source: "asset-a", digest: "a")
        let sameAsset = pick(source: "asset-a", digest: "changed")
        let noIdentifier = pick(source: nil, digest: "b")
        let sameContent = pick(source: nil, digest: "b")
        let next = pick(source: "asset-c", digest: "c")
        let batch = MediaDraftOrdering.merging([], picks: [first, sameAsset, noIdentifier, sameContent], deduplicate: true)
        XCTAssertEqual(batch.map(\.id), [first.id.uuidString, noIdentifier.id.uuidString])
        let merged = MediaDraftOrdering.merging(batch, picks: [sameAsset, sameContent, next], deduplicate: true)
        XCTAssertEqual(merged.map(\.id), [first.id.uuidString, noIdentifier.id.uuidString, next.id.uuidString])
        let restored = pick(source: nil, digest: "a")
        let pickedAgain = pick(source: "asset-a", digest: "a")
        let resumed = MediaDraftOrdering.merging([.local(restored)], picks: [pickedAgain], deduplicate: true)
        XCTAssertEqual(resumed.map(\.id), [restored.id.uuidString])
        var kept = pick(source: nil, digest: "fitted-a")
        kept.thumbnailJPEG = Data("thumb-a".utf8)
        var exportedAgain = pick(source: "asset-a", digest: "exported-a")
        exportedAgain.thumbnailJPEG = Data("thumb-a".utf8)
        let firstItem = MediaDraftOrdering.merging([.local(kept)], picks: [exportedAgain], deduplicate: true)
        XCTAssertEqual(firstItem.map(\.id), [kept.id.uuidString])
    }

    func testMediaMergingStopsAtTwentyWithoutReorderingOrDeduplicatingRemote() throws {
        let picks = (0..<25).map { pick(source: "asset-\($0)", digest: "\($0)") }
        let first = MediaDraftOrdering.merging([], picks: Array(picks.prefix(18)), deduplicate: true)
        let merged = MediaDraftOrdering.merging(first, picks: picks, deduplicate: true)
        XCTAssertEqual(merged.count, 20)
        XCTAssertEqual(merged.map(\.id), picks.prefix(20).map { $0.id.uuidString })
        let part = try JSONDecoder().decode(MediaAssetPart.self, from: Data(#"{"id":"part","assetId":"asset-0","type":"image"}"#.utf8))
        let remoteAndLocal = MediaDraftOrdering.merging([.remote(part)], picks: [picks[0]], deduplicate: true)
        XCTAssertEqual(remoteAndLocal.count, 2)
        XCTAssertEqual(remoteAndLocal.first?.id, "remote-part")
    }

    func testMediaMoveRejectsForeignTargetsAndPreservesEveryItem() {
        var cells = (0..<3).map { MediaDraftCell.local(pick(source: "\($0)", digest: "\($0)")) }
        let ids = cells.map(\.id)
        XCTAssertTrue(MediaDraftOrdering.move(&cells, source: ids[0], target: ids[2]))
        XCTAssertEqual(cells.map(\.id), [ids[1], ids[2], ids[0]])
        XCTAssertTrue(MediaDraftOrdering.move(&cells, source: ids[0], target: ids[1]))
        XCTAssertEqual(cells.map(\.id), ids)
        XCTAssertFalse(MediaDraftOrdering.move(&cells, source: "external-drag", target: ids[1]))
        XCTAssertFalse(MediaDraftOrdering.move(&cells, source: ids[0], target: "outside-grid"))
        XCTAssertFalse(MediaDraftOrdering.move(&cells, source: ids[0], target: ids[0]))
        XCTAssertEqual(cells.map(\.id), ids)
        XCTAssertEqual(Set(cells.map(\.id)).count, ids.count)
    }

    // MARK: - 登录互斥、字素限制和绑定仪式

    func testAuthOperationMutualExclusionAndIndependentTitles() {
        let operations: [AuthOperation] = [.sendingCode, .loggingIn, .oneTap]
        for next in operations {
            var operation = AuthOperation.idle
            XCTAssertFalse(operation.begin(.idle))
            XCTAssertTrue(operation.begin(next))
            XCTAssertTrue(operation.isBusy)
            for other in operations { XCTAssertFalse(operation.begin(other)) }
            XCTAssertEqual(operation, next)
            operation = .idle
            XCTAssertFalse(operation.isBusy)
            XCTAssertTrue(operation.begin(.loggingIn))
        }
        XCTAssertEqual(AuthOperation.sendingCode.codeTitle(cooldown: 0), "发送中…")
        XCTAssertEqual(AuthOperation.sendingCode.loginTitle, "登录 / 注册")
        XCTAssertEqual(AuthOperation.loggingIn.loginTitle, "登录中…")
        XCTAssertEqual(AuthOperation.idle.codeTitle(cooldown: 30), "30s")
        XCTAssertEqual(AuthOperation.idle.codeTitle(cooldown: 0), "获取")
        XCTAssertEqual(AuthOperation.oneTap.oneTapTitle(ready: true), "正在拉起…")
        XCTAssertEqual(AuthOperation.idle.oneTapTitle(ready: false), "本机号码一键登录（暂不可用）")
    }

    func testRelationshipMessageCountsVisibleCharactersIncludingEmoji() {
        let symbols = ["👨‍👩‍👧‍👦", "🇨🇳", "👍🏽", "e\u{301}"]
        for symbol in symbols {
            let exactly = String(repeating: symbol, count: 300)
            XCTAssertTrue(RelationshipMessage.isValid(exactly))
            XCTAssertFalse(RelationshipMessage.isValid(exactly + symbol))
            XCTAssertEqual(RelationshipMessage.clamped(exactly + symbol), exactly)
            XCTAssertEqual(RelationshipMessage.clamped(exactly + symbol).count, 300)
        }
        XCTAssertTrue(RelationshipMessage.isValid(""))
    }

    func testOversizedRelationshipMessageNeverReachesAPI() async {
        var requestCount = 0
        let lock = NSLock()
        FixtureURLProtocol.handler = { _ in
            lock.withLock { requestCount += 1 }
            throw URLError(.badServerResponse)
        }
        let repository = AppRepository(api: makeClient(session: FixtureSessionStub(accessTokens: ["access"])))
        do {
            try await repository.requestUnbinding(reason: String(repeating: "爱", count: 301))
            XCTFail("超长留言不应提交")
        } catch {
            XCTAssertEqual((error as? BackendError)?.message, "留言不能超过 300 字")
        }
        XCTAssertEqual(lock.withLock { requestCount }, 0)
    }

    func testThemeRevealOnlyPresentsNewBindingOnce() {
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: false, linkId: nil, shownId: nil, handledId: nil, baselineLinked: false), .skip)
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: true, linkId: "", shownId: nil, handledId: nil, baselineLinked: false), .skip)
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: true, linkId: "new", shownId: nil, handledId: nil, baselineLinked: false), .present)
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: true, linkId: "new", shownId: nil, handledId: "new", baselineLinked: false), .skip)
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: true, linkId: "new", shownId: "new", handledId: nil, baselineLinked: false), .skip)
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: true, linkId: "restored", shownId: nil, handledId: nil, baselineLinked: true), .markShown)
        XCTAssertEqual(ThemeRevealDecision.evaluate(linked: true, linkId: "new", shownId: "old", handledId: "old", baselineLinked: false), .present)
    }

    func testNoticeKindsKeepLegacyErrorMeaning() {
        let center = NoticeCenter()
        center.info("提示")
        XCTAssertEqual(center.current?.kind, .info)
        XCTAssertEqual(center.current?.isError, false)
        center.success("已保存")
        XCTAssertEqual(center.current?.kind, .success)
        center.error("失败")
        XCTAssertEqual(center.current?.kind, .error)
        XCTAssertEqual(center.current?.isError, true)
        center.clear()
        XCTAssertNil(center.current)
    }

    private func pick(source: String?, digest: String) -> PickedMedia {
        PickedMedia(payload: .bytes(Data(digest.utf8)), filename: "photo.jpg", mime: "image/jpeg", isVideo: false,
                    thumbnailJPEG: nil, sourceIdentifier: source, contentDigest: digest)
    }

    private func imageFixture(exif: String?, tiff: String?) throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        var properties: [String: Any] = [:]
        if let exif { properties[kCGImagePropertyExifDictionary as String] = [kCGImagePropertyExifDateTimeOriginal as String: exif] }
        if let tiff { properties[kCGImagePropertyTIFFDictionary as String] = [kCGImagePropertyTIFFDateTime as String: tiff] }
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func videoFixture(creationDate: String?) async throws -> Data {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lover-fixture-\(UUID()).mov")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        if let creationDate {
            let metadata = AVMutableMetadataItem()
            metadata.identifier = .quickTimeMetadataCreationDate
            metadata.value = creationDate as NSString
            writer.metadata = [metadata]
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 16, AVVideoHeightKey: 16
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        XCTAssertTrue(writer.canAdd(input))
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        XCTAssertEqual(CVPixelBufferCreate(kCFAllocatorDefault, 16, 16, kCVPixelFormatType_32ARGB, nil, &buffer), kCVReturnSuccess)
        let pixel = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(pixel, [])
        if let address = CVPixelBufferGetBaseAddress(pixel) {
            memset(address, 0, CVPixelBufferGetDataSize(pixel))
        }
        CVPixelBufferUnlockBaseAddress(pixel, [])
        let deadline = Date().addingTimeInterval(5)
        while !input.isReadyForMoreMediaData && writer.status == .writing && Date() < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        guard input.isReadyForMoreMediaData else {
            writer.cancelWriting()
            throw URLError(.timedOut)
        }
        XCTAssertTrue(adaptor.append(pixel, withPresentationTime: .zero))
        writer.endSession(atSourceTime: CMTime(seconds: 1, preferredTimescale: 600))
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed)
        return try Data(contentsOf: url)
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
    let generation = UUID()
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