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

/// 对齐安卓 `ComposerMaxMediaPick`。
let mediaDraftMaxCount = 20

/// 对齐 `ReorderableMediaDraftGrid`：3 列间距 8，blush 底 / 居中视频角标 / 右上移除 / 左下序号，长按拖动换顺序。
struct MediaDraftGrid: View {
    @Environment(\.mood) private var mood
    @Binding var cells: [MediaDraftCell]
    var canEdit = true
    /// 对齐安卓 canRemoveAt：remote 项至少保留一张（创建页全部可删，传 false）。
    var keepAtLeastOne = true
    @State private var previewItem: DraftPreviewItem?

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                if canEdit {
                    tile(cell, index: index)
                        .draggable(cell.id) {
                            tile(cell, index: index).frame(width: 88, height: 88)
                        }
                        .dropDestination(for: String.self) { dropped, _ in
                            move(dropped.first, before: cell.id)
                        }
                } else {
                    tile(cell, index: index)
                }
            }
        }
        .fullScreenCover(item: $previewItem) { item in
            DraftPreviewView(item: item)
        }
    }

    private func tile(_ cell: MediaDraftCell, index: Int) -> some View {
        ZStack {
            preview(cell)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .background(mood.blush)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { previewItem = DraftPreviewItem(cell: cell) }
            if cell.isVideo {
                Image(systemName: "play.circle")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
            }
            if canRemove(cell) {
                Button {
                    cells.removeAll { $0.id == cell.id }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white, .black.opacity(0.4))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(mood.soft.opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    private func canRemove(_ cell: MediaDraftCell) -> Bool {
        guard canEdit else { return false }
        if case .local = cell { return true }
        return !keepAtLeastOne || cells.count > 1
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

/// 对齐安卓空态选图卡片：180h 圆角 28 softSurface + softOutline 描边，点按打开系统相册。
struct MediaPickEmptyCard: View {
    @Environment(\.mood) private var mood
    @Binding var cells: [MediaDraftCell]
    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        PhotosPicker(
            selection: $pickerItems,
            maxSelectionCount: max(1, mediaDraftMaxCount - cells.count),
            matching: .any(of: [.images, .videos])
        ) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(mood.blush).frame(width: 56, height: 56)
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 24))
                        .foregroundStyle(mood.soft)
                }
                Spacer().frame(height: 12)
                Text("添加照片或视频")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(mood.accent)
                Text("最多 \(mediaDraftMaxCount) 项，支持混选")
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 180)
            .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(mood.softOutline, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onChange(of: pickerItems) { _, items in
            appendPickedMedia(items, into: $cells, reset: $pickerItems)
        }
    }
}

/// 对齐安卓「继续添加（还可 N 项）」TextButton：图标 18 + 文案，soft 色。
struct MediaAddButton: View {
    @Environment(\.mood) private var mood
    @Binding var cells: [MediaDraftCell]
    @State private var pickerItems: [PhotosPickerItem] = []

    private var remaining: Int { max(0, mediaDraftMaxCount - cells.count) }

    var body: some View {
        if remaining > 0 {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: remaining, matching: .any(of: [.images, .videos])) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 16))
                    Text("继续添加（还可 \(remaining) 项）")
                        .font(.system(size: 15, weight: .medium))
                }
                .foregroundStyle(mood.soft)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onChange(of: pickerItems) { _, items in
                appendPickedMedia(items, into: $cells, reset: $pickerItems)
            }
        }
    }
}

/// 选图回批后加载并追加（受 20 项上限截断），对齐安卓 mergePicked / extras 逻辑。
private func appendPickedMedia(
    _ items: [PhotosPickerItem],
    into cells: Binding<[MediaDraftCell]>,
    reset: Binding<[PhotosPickerItem]>
) {
    guard !items.isEmpty else { return }
    reset.wrappedValue = []
    Task {
        let loaded = await GalleryFile.load(items)
        let room = mediaDraftMaxCount - cells.wrappedValue.count
        cells.wrappedValue.append(contentsOf: loaded.prefix(max(0, room)).map { .local($0) })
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
