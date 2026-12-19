import Foundation
import XCTest
@testable import Lover

final class StabilityTests: XCTestCase {
    func testBusinessDatesDoNotUseThirteenMonthCalendar() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-09-05T12:00:00Z"))
        XCTAssertEqual(Calendar(identifier: .hebrew).component(.month, from: date), 13)
        XCTAssertEqual(Calendar.localGregorian.component(.month, from: date), 9)
        XCTAssertTrue(dayString(date).hasPrefix("2026-09-"))
    }

    func testVideoDoesNotFallBackToOriginalForImagePreview() throws {
        let decoder = JSONDecoder()
        var part = try decoder.decode(MediaAssetPart.self, from: Data(#"{"type":"video","url":"movie"}"#.utf8))
        XCTAssertNil(part.previewURL)
        part.thumbnailUrl = "poster"
        XCTAssertEqual(part.previewURL, "poster")
        part.thumbnailUrl = nil
        part.type = "image"
        XCTAssertEqual(part.previewURL, "movie")
    }

    func testEditingRequiresCompleteAssetSnapshot() throws {
        func complete(_ json: String) throws -> Bool {
            try JSONDecoder().decode(MediaItem.self, from: Data(json.utf8)).hasCompleteAssetList
        }
        XCTAssertFalse(try complete("{}"))
        XCTAssertFalse(try complete(#"{"assets":"bad"}"#))
        XCTAssertFalse(try complete(#"{"assets":[{"assetId":"a"}]}"#))
        XCTAssertFalse(try complete(#"{"assets":[{"id":"p","assetId":"a"},{"id":"p","assetId":"b"}]}"#))
        XCTAssertTrue(try complete(#"{"assets":[]}"#))
        XCTAssertTrue(try complete(#"{"assets":[{"id":"p","assetId":"a"}]}"#))
    }

    func testDraftFileSurvivesUploadHandoffAndIsReclaimedOnlyWhenIdle() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TimelineDraftStore(root: root)
        let editor = UUID(), next = UUID(), job = UUID()
        let bytes = Data(repeating: 17, count: 1_600_000)
        let pick = PickedMedia(payload: .bytes(bytes), filename: "clip.mp4", mime: "video/mp4",
                               isVideo: true, thumbnailJPEG: Data([2]))
        let draft = TimelineDraftStore.Snapshot(caption: "待上传", date: Date(), picks: [pick])
        let empty = try await store.load(userId: "u", editor: editor)
        XCTAssertNil(empty)
        try await store.save(userId: "u", editor: editor, snapshot: draft)
        let loaded = try await store.load(userId: "u", editor: next)
        let restored = try XCTUnwrap(loaded)
        let file = try XCTUnwrap(restored.picks.first)
        guard case .file = file.payload else { return XCTFail("恢复时不应持有原视频 Data") }
        do {
            try await store.discard(userId: "u", editor: editor)
            XCTFail("旧页面不能删除新页面的草稿")
        } catch is CancellationError {}
        try await store.save(userId: "u", editor: next, snapshot: restored, jobId: job)
        let hidden = try await store.load(userId: "u", editor: editor)
        XCTAssertNil(hidden)
        XCTAssertEqual(try file.payload.digest(), try pick.payload.digest())
        let multipart = try await file.payload.multipartFile(header: Data([1]), trailer: Data([3]))
        defer { try? FileManager.default.removeItem(at: multipart) }
        XCTAssertEqual(try Data(contentsOf: multipart), Data([1]) + bytes + Data([3]))
        await store.markIdle([job])
        let recovered = try await store.load(userId: "u", editor: editor)
        XCTAssertEqual(recovered?.picks.first?.id, pick.id)
        try await store.discard(userId: "u", editor: editor)
    }

    func testFailedSaveAndUnreadableAssetCannotEraseCommittedManifest() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let store = TimelineDraftStore(root: root)
        let editor = UUID()
        _ = try await store.load(userId: "u", editor: editor)
        let pick = PickedMedia(payload: .bytes(Data([1])), filename: "a.jpg", mime: "image/jpeg",
                               isVideo: false, thumbnailJPEG: Data([2]))
        try await store.save(userId: "u", editor: editor, snapshot: .init(caption: "原稿", date: Date(), picks: [pick]))
        let dir = root.appendingPathComponent("timeline-draft/u")
        let manifest = dir.appendingPathComponent("manifest.json")
        let before = try Data(contentsOf: manifest)
        let invalid = try LocalMediaFile(image: Data([3]))
        try fm.removeItem(at: invalid.url)
        var replacement = pick
        replacement.id = UUID()
        replacement.payload = .file(invalid)
        do {
            try await store.save(userId: "u", editor: editor, snapshot: .init(caption: "新稿", date: Date(), picks: [replacement]))
            XCTFail("素材写入失败必须中断提交")
        } catch { XCTAssertEqual(try Data(contentsOf: manifest), before) }
        try fm.removeItem(at: dir.appendingPathComponent("\(pick.id.uuidString).jpg"))
        do {
            _ = try await store.load(userId: "u", editor: editor)
            XCTFail("不能把损坏的草稿当成空草稿")
        } catch { XCTAssertEqual(try Data(contentsOf: manifest), before) }
    }
}
