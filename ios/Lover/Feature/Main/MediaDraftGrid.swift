import AVFoundation
import AVKit
import PhotosUI
import SwiftUI
import UIKit

enum MediaDraftCell: Identifiable {
    case remote(MediaAssetPart)
    case local(PickedMedia)

    var id: String {
        switch self {
        case .remote(let part):
            return "remote-\(part.id.isEmpty ? part.assetId : part.id)"
        case .local(let pick):
            return pick.id.uuidString
        }
    }

    var isVideo: Bool {
        switch self {
        case .remote(let part): return part.type == "video"
        case .local(let pick): return pick.isVideo
        }
    }
}

/// 对齐 `ReorderableMediaDraftGrid`：长按拖动换顺序，最多 20 项。
struct MediaDraftGrid: View {
    @Binding var cells: [MediaDraftCell]
    var canEdit = true
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var previewItem: DraftPreviewItem?

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(cells.isEmpty ? "添加照片或视频" : "已选 \(cells.count) 项 · 点击预览 · 长按排序")
                .font(.system(size: 13))
                .foregroundStyle(Color(hex: 0x8A817C))
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(cells) { cell in
                    if canEdit {
                        tile(cell)
                            .draggable(cell.id) {
                                tile(cell).frame(width: 88, height: 88)
                            }
                            .dropDestination(for: String.self) { dropped, _ in
                                move(dropped.first, before: cell.id)
                            }
                    } else {
                        tile(cell)
                    }
                }
                if canEdit && cells.count < 20 {
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: 20 - cells.count, matching: .any(of: [.images, .videos])) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(hex: 0xE7E5E4), lineWidth: 1)
                            .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .aspectRatio(1, contentMode: .fit)
                            .overlay { Image(systemName: "plus").foregroundStyle(Color(hex: 0xE88998)) }
                    }
                }
            }
            if canEdit {
                Text("长按拖动可调整顺序").font(.system(size: 12)).foregroundStyle(Color(hex: 0x8A817C))
                Text("最多 20 项，支持混选").font(.system(size: 12)).foregroundStyle(Color(hex: 0x8A817C))
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            let batch = items
            pickerItems = []
            Task {
                let loaded = await GalleryFile.load(batch)
                let room = 20 - cells.count
                cells.append(contentsOf: loaded.prefix(room).map { .local($0) })
            }
        }
        .fullScreenCover(item: $previewItem) { item in
            DraftPreviewView(item: item)
        }
    }

    private func tile(_ cell: MediaDraftCell) -> some View {
        ZStack(alignment: .topTrailing) {
            preview(cell)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { previewItem = DraftPreviewItem(cell: cell) }
            if cell.isVideo {
                Image(systemName: "play.circle.fill")
                    .foregroundStyle(.white)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            if canEdit {
                Button {
                    if cells.count > 1 || {
                        if case .local = cell { return true }
                        return false
                    }() {
                        cells.removeAll { $0.id == cell.id }
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white, .black.opacity(0.45))
                }
                .padding(4)
            }
        }
    }

    @ViewBuilder
    private func preview(_ cell: MediaDraftCell) -> some View {
        switch cell {
        case .remote(let part):
            RemoteImage(urlString: part.previewURL)
        case .local(let pick):
            if let image = UIImage(data: pick.thumbnailJPEG ?? pick.data), !pick.isVideo || pick.thumbnailJPEG != nil {
                Image(uiImage: image).resizable().scaledToFill()
            } else if pick.isVideo {
                Color.black.opacity(0.72)
            } else if let image = UIImage(data: pick.data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.black.opacity(0.06)
            }
        }
    }

    private func move(_ source: String?, before target: String) -> Bool {
        guard let source, source != target,
              let from = cells.firstIndex(where: { $0.id == source }),
              let to = cells.firstIndex(where: { $0.id == target }) else { return false }
        let item = cells.remove(at: from)
        cells.insert(item, at: to)
        return true
    }
}

private struct DraftPreviewItem: Identifiable {
    let id = UUID()
    let url: URL?
    let image: UIImage?
    let videoData: Data?
    let isVideo: Bool

    init(cell: MediaDraftCell) {
        switch cell {
        case .remote(let part):
            isVideo = part.type == "video"
            url = URL(string: part.url.isEmpty ? (part.previewURL ?? "") : part.url)
            image = nil
            videoData = nil
        case .local(let pick):
            isVideo = pick.isVideo
            if pick.isVideo {
                url = nil
                image = nil
                videoData = pick.data
            } else {
                url = nil
                image = UIImage(data: pick.data)
                videoData = nil
            }
        }
    }
}

private struct DraftPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    let item: DraftPreviewItem

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea().onTapGesture { dismiss() }
            if item.isVideo, let url = item.url {
                DraftVideoPlayer(url: url)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if item.isVideo, let data = item.videoData {
                DraftVideoDataPlayer(data: data)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let image = item.image {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let url = item.url {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    ProgressView().tint(.white)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.2), in: Circle())
            }
            .padding(20)
        }
    }
}

private struct DraftVideoDataPlayer: View {
    let data: Data
    @State private var player: AVPlayer?
    @State private var temporaryURL: URL?

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
            } else {
                ProgressView().tint(.white)
            }
        }
        .task {
            guard player == nil else { return }
            let payload = data
            let url = await Task.detached(priority: .userInitiated) {
                let file = FileManager.default.temporaryDirectory
                    .appendingPathComponent("lover-preview-\(UUID().uuidString).mp4")
                try payload.write(to: file, options: .atomic)
                return file
            }.result
            guard case .success(let file) = url else { return }
            guard !Task.isCancelled else {
                try? FileManager.default.removeItem(at: file)
                return
            }
            temporaryURL = file
            let created = AVPlayer(url: file)
            player = created
            created.play()
        }
        .onDisappear {
            player?.pause()
            player?.replaceCurrentItem(with: nil)
            if let temporaryURL {
                try? FileManager.default.removeItem(at: temporaryURL)
            }
        }
    }
}

private struct DraftVideoPlayer: View {
    @State private var player: AVPlayer

    init(url: URL) {
        _player = State(initialValue: AVPlayer(url: url))
    }

    var body: some View {
        VideoPlayer(player: player)
            .onAppear { player.play() }
            .onDisappear {
                player.pause()
                player.replaceCurrentItem(with: nil)
            }
    }
}
