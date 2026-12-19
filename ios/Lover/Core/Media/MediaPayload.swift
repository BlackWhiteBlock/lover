import CryptoKit
import Foundation

/// 相册提供的 URL 只在导入回调内有效。编辑、预览和上传共享一个独立的文件引用。
final class LocalMediaFile: Sendable {
    let url: URL
    let size: Int

    init(source: URL, fromDraft: Bool = false) throws {
        let fm = FileManager.default
        let values = try source.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let count = values.fileSize, count > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        size = count
        url = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(source.pathExtension)
        // 草稿目录在入队时会移动。保留单独的硬链接，不依赖原路径，也不复制视频内容。
        if fromDraft {
            try Self.linkOrCopy(source, to: url)
        } else {
            do { try fm.copyItem(at: source, to: url) }
            catch {
                try? fm.removeItem(at: url)
                throw error
            }
        }
    }

    init(image: Data) throws {
        size = image.count
        url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).jpg")
        try image.write(to: url, options: .atomic)
    }

    static func linkOrCopy(_ source: URL, to destination: URL) throws {
        let fm = FileManager.default
        do {
            try fm.linkItem(at: source, to: destination)
        } catch {
            let staging = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
            defer { try? fm.removeItem(at: staging) }
            try fm.copyItem(at: source, to: staging)
            try fm.moveItem(at: staging, to: destination)
        }
    }

    deinit {
        let file = url
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: file) }
    }
}

enum MediaPayload: Sendable {
    case bytes(Data)
    case file(LocalMediaFile)

    var count: Int {
        switch self {
        case .bytes(let data): data.count
        case .file(let file): file.size
        }
    }

    private func forEachChunk(_ consume: (Data) throws -> Void) throws {
        try Task.checkCancellation()
        switch self {
        case .bytes(let data):
            try consume(data)
        case .file(let file):
            let reader = try FileHandle(forReadingFrom: file.url)
            defer { try? reader.close() }
            var remaining = file.size
            while remaining > 0 {
                try Task.checkCancellation()
                guard let data = try reader.read(upToCount: min(512 * 1024, remaining)), !data.isEmpty else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                try consume(data)
                remaining -= data.count
            }
        }
    }

    func digest() throws -> String {
        var hash = SHA256()
        try forEachChunk { hash.update(data: $0) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func persist(to url: URL) throws {
        switch self {
        case .bytes(let data): try data.write(to: url, options: .atomic)
        case .file(let file): try LocalMediaFile.linkOrCopy(file.url, to: url)
        }
    }

    func multipartFile(header: Data, trailer: Data) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lover-upload-\(UUID())")
        do {
            try header.write(to: url)
            let writer = try FileHandle(forWritingTo: url)
            do {
                try writer.seekToEnd()
                try forEachChunk { try writer.write(contentsOf: $0) }
                try writer.write(contentsOf: trailer)
            } catch {
                try? writer.close()
                throw error
            }
            try writer.close()
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}
