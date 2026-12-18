import Foundation

/// 新建时光的一份本地草稿。照片和视频写进应用目录，下次点创建直接打开。
enum TimelineDraftStore {
    struct Snapshot {
        var caption: String
        var date: Date
        var picks: [PickedMedia]
    }

    static func load(userId: String) -> Snapshot? {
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
            ]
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

    static func sizeProblem(_ pick: PickedMedia) -> String? {
        let limit = pick.isVideo ? 200 * 1024 * 1024 : 30 * 1024 * 1024
        guard pick.data.count > limit else { return nil }
        return pick.isVideo ? "视频不能超过 200 MB" : "图片不能超过 30 MB"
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

    private static func date(from day: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: day)
    }
}
