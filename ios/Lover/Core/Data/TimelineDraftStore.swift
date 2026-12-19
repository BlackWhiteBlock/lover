import CryptoKit
import Foundation

/// 新建时光的一份本地草稿。照片和视频写进应用目录，下次点创建直接打开。
enum TimelineDraftStore {
    struct Snapshot {
        var caption: String
        var date: Date
        var picks: [PickedMedia]
    }

    private static var busyJobIds = Set<String>()

    static func load(userId: String) -> Snapshot? {
        reclaimIdle(userId: userId)
        let dir = directory(userId)
        let manifestURL = dir.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let caption = json["caption"] as? String ?? ""
        let day = json["date"] as? String ?? ""
        let items = json["items"] as? [[String: Any]] ?? []
        var picks: [PickedMedia] = []
        for item in items {
            guard let name = item["name"] as? String, !name.contains("/"), !name.contains("..") else { continue }
            let file = dir.appendingPathComponent(name)
            guard let bytes = try? Data(contentsOf: file), !bytes.isEmpty else { continue }
            let id = UUID(uuidString: (item["id"] as? String) ?? "") ?? UUID()
            var pick = PickedMedia(
                id: id,
                data: bytes,
                filename: item["filename"] as? String ?? name,
                mime: item["mime"] as? String ?? "image/jpeg",
                isVideo: item["video"] as? Bool ?? false
            )
            pick.sourceIdentifier = item["source"] as? String
            pick.contentDigest = (item["digest"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? digest(bytes)
            if let taken = item["takenAt"] as? Double {
                pick.takenAt = Date(timeIntervalSince1970: taken)
            }
            let thumbName = item["thumb"] as? String ?? ""
            if !thumbName.isEmpty {
                pick.thumbnailJPEG = try? Data(contentsOf: dir.appendingPathComponent(thumbName))
            }
            picks.append(pick)
        }
        guard !caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !picks.isEmpty else {
            discard(userId: userId)
            return nil
        }
        return Snapshot(caption: caption, date: date(from: day) ?? Date(), picks: picks)
    }

    static func save(userId: String, caption: String, date: Date, picks: [PickedMedia]) {
        let trimmed = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty && picks.isEmpty {
            discard(userId: userId)
            return
        }
        let dir = directory(userId)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var items: [[String: Any]] = []
        var keep = Set<String>(["manifest.json"])
        for pick in picks {
            let ext = (pick.filename as NSString).pathExtension
            let name = ext.isEmpty ? pick.id.uuidString : "\(pick.id.uuidString).\(ext)"
            let file = dir.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: file.path) || fileSize(file) != pick.data.count {
                try? pick.data.write(to: file, options: .atomic)
            }
            keep.insert(name)
            var item: [String: Any] = [
                "id": pick.id.uuidString,
                "name": name,
                "filename": pick.filename,
                "mime": pick.mime,
                "video": pick.isVideo,
                "digest": pick.contentDigest ?? digest(pick.data),
            ]
            if let source = pick.sourceIdentifier, !source.isEmpty {
                item["source"] = source
            }
            if let takenAt = pick.takenAt {
                item["takenAt"] = takenAt.timeIntervalSince1970
            }
            if let thumb = pick.thumbnailJPEG {
                let thumbName = "thumb-\(pick.id.uuidString).jpg"
                let thumbFile = dir.appendingPathComponent(thumbName)
                if !FileManager.default.fileExists(atPath: thumbFile.path) || fileSize(thumbFile) != thumb.count {
                    try? thumb.write(to: thumbFile, options: .atomic)
                }
                item["thumb"] = thumbName
                keep.insert(thumbName)
            }
            items.append(item)
        }
        if let existing = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in existing where !keep.contains(file.lastPathComponent) {
                try? FileManager.default.removeItem(at: file)
            }
        }
        let payload: [String: Any] = [
            "caption": trimmed,
            "date": dayString(date),
            "items": items,
        ]
        if let body = try? JSONSerialization.data(withJSONObject: payload) {
            try? body.write(to: dir.appendingPathComponent("manifest.json"), options: .atomic)
        }
    }

    static func discard(userId: String) {
        try? FileManager.default.removeItem(at: directory(userId))
    }

    /// 把草稿目录交给上传任务。创建页不再恢复这批照片；进程结束后空闲任务会回到草稿。
    static func adopt(userId: String, jobId: String) {
        let src = directory(userId)
        let manifest = src.appendingPathComponent("manifest.json")
        guard FileManager.default.fileExists(atPath: manifest.path) else { return }
        let dest = jobDirectory(userId: userId, jobId: jobId)
        try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.moveItem(at: src, to: dest)
            busyJobIds.insert(safeId(jobId))
        } catch {
            return
        }
    }

    static func release(userId: String, jobId: String) {
        busyJobIds.remove(safeId(jobId))
        try? FileManager.default.removeItem(at: jobDirectory(userId: userId, jobId: jobId))
    }

    private static func reclaimIdle(userId: String) {
        let draft = directory(userId)
        if FileManager.default.fileExists(atPath: draft.appendingPathComponent("manifest.json").path) { return }
        let root = uploadsRoot(userId)
        guard let names = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let idle = names.filter { url in
            !busyJobIds.contains(url.lastPathComponent)
                && FileManager.default.fileExists(atPath: url.appendingPathComponent("manifest.json").path)
        }
        guard let newest = idle.max(by: { lhs, rhs in
            let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return left < right
        }) else { return }
        try? FileManager.default.createDirectory(at: draft.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: draft)
        try? FileManager.default.moveItem(at: newest, to: draft)
    }

    static func sizeProblem(_ pick: PickedMedia) -> String? {
        let limit = pick.isVideo ? 200 * 1024 * 1024 : 30 * 1024 * 1024
        guard pick.data.count > limit else { return nil }
        return pick.isVideo ? "视频不能超过 200 MB" : "图片不能超过 30 MB"
    }

    private static func jobDirectory(userId: String, jobId: String) -> URL {
        uploadsRoot(userId).appendingPathComponent(safeId(jobId), isDirectory: true)
    }

    private static func uploadsRoot(_ userId: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("timeline-upload", isDirectory: true)
            .appendingPathComponent(safeId(userId), isDirectory: true)
    }

    private static func safeId(_ value: String) -> String {
        let mapped = value.map { character -> Character in
            if character.isLetter || character.isNumber || character == "-" || character == "_" { return character }
            return "_"
        }
        let folder = String(mapped.prefix(80))
        return folder.isEmpty ? "local" : folder
    }

    private static func directory(_ userId: String) -> URL {
        let safe = userId.map { character -> Character in
            if character.isLetter || character.isNumber || character == "-" || character == "_" { return character }
            return "_"
        }
        let folder = String(safe.prefix(80))
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("timeline-draft", isDirectory: true)
            .appendingPathComponent(folder.isEmpty ? "local" : folder, isDirectory: true)
    }

    private static func fileSize(_ url: URL) -> Int {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? -1
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func date(from day: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: day)
    }
}
