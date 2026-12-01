import PhotosUI
import SwiftUI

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
    }

    private func tile(_ cell: MediaDraftCell) -> some View {
        ZStack(alignment: .topTrailing) {
            preview(cell)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
