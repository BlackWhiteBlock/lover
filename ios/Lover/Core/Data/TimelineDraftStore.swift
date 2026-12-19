import Foundation

/// 新建时光的一份本地草稿。照片和视频写进应用目录，下次点创建直接打开。
actor TimelineDraftStore {
    static let shared = TimelineDraftStore()
    static let videoLimit = 200 * 1024 * 1024

    struct Snapshot: Sendable {
        var caption: String
        var date: Date
        var picks: [PickedMedia]
    }

    private var busyJobIds = Set<String>()
    private var editors: [String: UUID] = [:]
    private let fm = FileManager.default
    private let root: URL?

    init(root: URL? = nil) { self.root = root }

    func load(userId: String, editor: UUID) throws -> Snapshot? {
        try Task.checkCancellation()
        editors[userId] = editor
        try reclaimIdle(userId: userId)
        let dir = try directory(userId)
        let manifestURL = dir.appendingPathComponent("manifest.json")
        let data: Data
        do { data = try Data(contentsOf: manifestURL) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let caption = json["caption"] as? String,
              let day = json["date"] as? String,
              let items = json["items"] as? [[String: Any]], items.count <= 20 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var picks: [PickedMedia] = []
        for item in items {
            try Task.checkCancellation()
            guard let name = item["name"] as? String, !name.contains("/"), !name.contains(".."),
                  let id = UUID(uuidString: item["id"] as? String ?? ""),
                  !picks.contains(where: { $0.id == id }) else { throw CocoaError(.fileReadCorruptFile) }
            let file = dir.appendingPathComponent(name)
            let local = try LocalMediaFile(source: file, fromDraft: true)
            if let size = item["size"] as? Int, size != local.size { throw CocoaError(.fileReadCorruptFile) }
            var pick = PickedMedia(
                id: id,
                payload: .file(local),
                filename: item["filename"] as? String ?? name,
                mime: item["mime"] as? String ?? "image/jpeg",
                isVideo: item["video"] as? Bool ?? false
            )
            pick.sourceIdentifier = item["source"] as? String
            pick.contentDigest = item["digest"] as? String
            pick.sourceDigest = item["sourceDigest"] as? String
            if pick.contentDigest?.isEmpty != false { pick.contentDigest = try pick.payload.digest() }
            if let taken = item["takenAt"] as? Double {
                pick.takenAt = Date(timeIntervalSince1970: taken)
            }
            let thumbName = item["thumb"] as? String ?? ""
            if !thumbName.isEmpty, !thumbName.contains("/"), !thumbName.contains("..") {
                pick.thumbnailJPEG = try? Data(contentsOf: dir.appendingPathComponent(thumbName))
            }
            if pick.thumbnailJPEG == nil, !pick.isVideo {
                pick.thumbnailJPEG = DisplayImageFit.previewJPEG(at: local.url)
            }
            picks.append(pick)
        }
        return Snapshot(caption: caption, date: date(from: day) ?? Date(), picks: picks)
    }

    func save(userId: String, editor: UUID, snapshot: Snapshot, jobId: UUID? = nil) throws {
        try Task.checkCancellation()
        guard editors[userId] == editor else { throw CancellationError() }
        let picks = snapshot.picks
        let trimmed = snapshot.caption.trimmingCharacters(in: .whitespacesAndNewlines)
        let dir = try directory(userId)
        if trimmed.isEmpty && picks.isEmpty {
            try removeIfPresent(dir)
            return
        }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var items: [[String: Any]] = []
        var keep = Set<String>(["manifest.json"])
        for pick in picks {
            let ext = (pick.filename as NSString).pathExtension
            let name = ext.isEmpty ? pick.id.uuidString : "\(pick.id.uuidString).\(ext)"
            let file = dir.appendingPathComponent(name)
            try Task.checkCancellation()
            if !fm.fileExists(atPath: file.path) {
                try pick.payload.persist(to: file)
            }
            guard fileSize(file) == pick.payload.count else { throw CocoaError(.fileReadCorruptFile) }
            keep.insert(name)
            var item: [String: Any] = [
                "id": pick.id.uuidString,
                "name": name,
                "filename": pick.filename,
                "mime": pick.mime,
                "video": pick.isVideo,
                "size": pick.payload.count,
                "digest": try pick.contentDigest ?? pick.payload.digest(),
            ]
            if let source = pick.sourceIdentifier, !source.isEmpty {
                item["source"] = source
            }
            if let sourceDigest = pick.sourceDigest, !sourceDigest.isEmpty {
                item["sourceDigest"] = sourceDigest
            }
            if let takenAt = pick.takenAt {
                item["takenAt"] = takenAt.timeIntervalSince1970
            }
            if let thumb = pick.thumbnailJPEG {
                let thumbName = "thumb-\(pick.id.uuidString).jpg"
                let thumbFile = dir.appendingPathComponent(thumbName)
                if fileSize(thumbFile) != thumb.count {
                    try thumb.write(to: thumbFile, options: .atomic)
                }
                item["thumb"] = thumbName
                keep.insert(thumbName)
            }
            items.append(item)
        }
        let payload: [String: Any] = [
            "caption": trimmed,
            "date": dayString(snapshot.date),
            "items": items,
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        try Task.checkCancellation()
        try body.write(to: dir.appendingPathComponent("manifest.json"), options: .atomic)
        // 清单成功切换才回收旧文件；清理失败不影响任一已提交快照。
        if let existing = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in existing where !keep.contains(file.lastPathComponent) {
                try? fm.removeItem(at: file)
            }
        }
        if let jobId {
            let dest = try uploadsRoot(userId).appendingPathComponent(jobId.uuidString, isDirectory: true)
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: dir, to: dest)
            busyJobIds.insert(jobId.uuidString)
            editors[userId] = nil
        }
    }

    func discard(userId: String, editor: UUID) throws {
        guard editors[userId] == editor else { throw CancellationError() }
        try removeIfPresent(directory(userId))
        editors[userId] = nil
    }

    private func removeIfPresent(_ url: URL) throws {
        do { try fm.removeItem(at: url) }
        catch CocoaError.fileNoSuchFile { return }
    }

    func markIdle(_ ids: [UUID]) {
        for id in ids { busyJobIds.remove(id.uuidString) }
    }

    func release(userId: String, jobId: UUID) {
        busyJobIds.remove(jobId.uuidString)
        do { try removeIfPresent(uploadsRoot(userId).appendingPathComponent(jobId.uuidString)) }
        catch { NSLog("未能清理上传草稿：%@", error.localizedDescription) }
    }

    private func reclaimIdle(userId: String) throws {
        let draft = try directory(userId)
        if FileManager.default.fileExists(atPath: draft.appendingPathComponent("manifest.json").path) { return }
        let root = try uploadsRoot(userId)
        let names: [URL]
        do { names = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) }
        catch CocoaError.fileReadNoSuchFile { return }
        let idle = names.filter { url in
            !busyJobIds.contains(url.lastPathComponent)
                && FileManager.default.fileExists(atPath: url.appendingPathComponent("manifest.json").path)
        }
        guard let newest = idle.max(by: { lhs, rhs in
            let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return left < right
        }) else { return }
        try fm.createDirectory(at: draft.deletingLastPathComponent(), withIntermediateDirectories: true)
        try removeIfPresent(draft)
        try fm.moveItem(at: newest, to: draft)
    }

    static func sizeProblem(_ pick: PickedMedia) -> String? {
        let limit = pick.isVideo ? videoLimit : 30 * 1024 * 1024
        guard pick.payload.count > limit else { return nil }
        return pick.isVideo ? "视频不能超过 200 MB" : "图片不能超过 30 MB"
    }

    private func baseURL() throws -> URL {
        if let root { return root }
        return try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    }

    private func uploadsRoot(_ userId: String) throws -> URL {
        try baseURL().appendingPathComponent("timeline-upload", isDirectory: true)
            .appendingPathComponent(safeId(userId), isDirectory: true)
    }

    private func safeId(_ value: String) -> String {
        let mapped = value.map { character -> Character in
            if character.isLetter || character.isNumber || character == "-" || character == "_" { return character }
            return "_"
        }
        let folder = String(mapped.prefix(80))
        return folder.isEmpty ? "local" : folder
    }

    private func directory(_ userId: String) throws -> URL {
        try baseURL().appendingPathComponent("timeline-draft", isDirectory: true)
            .appendingPathComponent(safeId(userId), isDirectory: true)
    }

    private func fileSize(_ url: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? -1
    }

    private func date(from day: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: day)
    }
}
