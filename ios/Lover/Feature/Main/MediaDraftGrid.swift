import AVFoundation
import AVKit
import Photos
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

struct MediaDraftMergeOutcome {
    let cells: [MediaDraftCell]
    let skipped: Int
    let duplicateIDs: Set<String>
}

enum MediaDraftOrdering {
    static func merge(_ cells: [MediaDraftCell], picks: [PickedMedia], deduplicate: Bool) -> MediaDraftMergeOutcome {
        var result = cells
        var kept: [(id: String, pick: PickedMedia)] = cells.compactMap { cell in
            if case .local(let pick) = cell { return (cell.id, pick) }
            return nil
        }
        var skipped = 0
        var duplicateIDs: Set<String> = []
        for pick in picks {
            guard result.count < mediaDraftMaxCount else { break }
            if deduplicate, let match = kept.first(where: { $0.pick.matchesSelection(of: pick) }) {
                skipped += 1
                duplicateIDs.insert(match.id)
                continue
            }
            let cell = MediaDraftCell.local(pick)
            result.append(cell)
            kept.append((cell.id, pick))
        }
        return MediaDraftMergeOutcome(cells: result, skipped: skipped, duplicateIDs: duplicateIDs)
    }

    static func merging(_ cells: [MediaDraftCell], picks: [PickedMedia], deduplicate: Bool) -> [MediaDraftCell] {
        merge(cells, picks: picks, deduplicate: deduplicate).cells
    }

    @discardableResult
    static func move(_ cells: inout [MediaDraftCell], source: String, target: String) -> Bool {
        guard source != target,
              let from = cells.firstIndex(where: { $0.id == source }),
              let to = cells.firstIndex(where: { $0.id == target }) else { return false }
        cells.insert(cells.remove(at: from), at: to)
        return true
    }
}

private struct MediaCellFrames: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct MediaGridFrame: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

/// 对齐 `ReorderableMediaDraftGrid`：3 列间距 8，blush 底 / 居中视频角标 / 右上移除 / 左下序号，长按拖动换顺序。
struct MediaDraftGrid: View {
    @Environment(\.mood) private var mood
    @Binding var cells: [MediaDraftCell]
    var canEdit = true
    /// 对齐安卓 canRemoveAt：remote 项至少保留一张（创建页全部可删，传 false）。
    var keepAtLeastOne = true
    var problemIndex: Int? = nil
    var duplicateIDs: Set<String> = []
    var duplicateFlashToken: Int = 0
    @State private var previewItem: DraftPreviewItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragActiveArmed = false
    private var dragActive: Bool { dragActiveArmed && draggedID != nil }
    @State private var draggedID: String?
    @State private var dragLocation: CGPoint?
    @State private var touchOffset = CGSize.zero
    @State private var cellFrames: [String: CGRect] = [:]
    @State private var gridFrame: CGRect = .zero
    @State private var dragSize = CGSize.zero
    @State private var insideGrid = false

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                if canEdit {
                    tile(cell, index: index)
                        .overlay {
                            MediaCellTouchSurface(
                                reorderEnabled: cells.count > 1,
                                onTap: {
                                    if case .local(let pick) = cell, !pick.ready { return }
                                    previewItem = DraftPreviewItem(cell: cell)
                                },
                                onBegan: { beginReorder(cell.id, at: $0) },
                                onChanged: { updateReorder(cell.id, at: $0) },
                                onEnded: { clearDrag() }
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: MediaCellFrames.self, value: [cell.id: geometry.frame(in: .global)])
                            }
                        }
                        .opacity(dragActive && draggedID == cell.id ? 0.28 : (dragActive && draggedID != cell.id ? 0.72 : 1))
                } else {
                    tile(cell, index: index)
                        .onTapGesture {
                            if case .local(let pick) = cell, !pick.ready { return }
                            previewItem = DraftPreviewItem(cell: cell)
                        }
                }
            }
        }
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: MediaGridFrame.self, value: geometry.frame(in: .global))
            }
        }
        .overlay {
            GeometryReader { _ in
                if dragActive, let draggedID, let cell = cells.first(where: { $0.id == draggedID }), let dragLocation {
                    tile(cell, index: cells.firstIndex(where: { $0.id == draggedID }) ?? 0, showDuplicate: false)
                        .frame(width: dragSize.width, height: dragSize.height)
                        .scaleEffect(reduceMotion ? 1 : 1.08)
                        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                        .position(
                            x: dragLocation.x - gridFrame.minX - touchOffset.width,
                            y: dragLocation.y - gridFrame.minY - touchOffset.height
                        )
                }
            }
            .allowsHitTesting(false)
        }
        .onPreferenceChange(MediaCellFrames.self) { frames in
            if !dragActive { cellFrames = frames }
        }
        .onPreferenceChange(MediaGridFrame.self) { gridFrame = $0 }
        .onDisappear { clearDrag() }
        .fullScreenCover(item: $previewItem) { item in
            DraftPreviewView(item: item)
        }
    }

    private func tile(_ cell: MediaDraftCell, index: Int, showDuplicate: Bool = true) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                preview(cell)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            .clipped()
            .background(mood.blush)
            .overlay {
                if cell.isVideo {
                    Image(systemName: "play.circle")
                        .font(.system(size: 28))
                        .foregroundStyle(.white)
                }
            }
            .overlay(alignment: .topTrailing) {
                if canRemove(cell) {
                    Button {
                        cells.removeAll { $0.id == cell.id }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(.white, .black.opacity(0.4))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("移除第 \(index + 1) 项媒体")
                    .buttonStyle(LoverPressStyle())
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text("\(index + 1)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(mood.soft.opacity(0.9), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .padding(6)
            }
            .overlay {
                if problemIndex == index {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(red: 0.89, green: 0.36, blue: 0.36), lineWidth: 2)
                    Text("过大")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.89, green: 0.36, blue: 0.36), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                if showDuplicate, problemIndex != index, duplicateFlashToken > 0, duplicateIDs.contains(cell.id) {
                    DuplicateBorderPulse(token: duplicateFlashToken, color: mood.accent)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
            if let thumb = pick.thumbnailJPEG {
                LocalThumbView(data: thumb)
            } else {
                ZStack {
                    if pick.isVideo { Color.black.opacity(0.72) }
                    else { Color.black.opacity(0.06) }
                    ProgressView()
                        .tint(pick.isVideo ? .white : nil)
                }
            }
        }
    }

    private func beginReorder(_ id: String, at point: CGPoint) {
        guard cells.count > 1 else { return }
        draggedID = id
        dragActiveArmed = true
        if let frame = cellFrames[id] {
            touchOffset = CGSize(width: point.x - frame.midX, height: point.y - frame.midY)
            dragSize = frame.size
        } else {
            touchOffset = .zero
            dragSize = CGSize(width: 96, height: 96)
        }
        dragLocation = point
        insideGrid = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func updateReorder(_ id: String, at point: CGPoint) {
        guard draggedID == id else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            dragLocation = point
        }
        let bounds = (gridFrame == .zero ? cellFrames.values.reduce(CGRect.null) { $0.union($1) } : gridFrame)
            .insetBy(dx: -16, dy: -16)
        insideGrid = bounds.contains(point)
        guard insideGrid, let target = reorderTarget(at: point), target != id else { return }
        withAnimation(reduceMotion ? nil : .interactiveSpring(response: 0.32, dampingFraction: 0.9)) {
            _ = MediaDraftOrdering.move(&cells, source: id, target: target)
        }
    }

    private func reorderTarget(at point: CGPoint) -> String? {
        if let hit = cellFrames.first(where: { $0.key != draggedID && $0.value.insetBy(dx: -4, dy: -4).contains(point) })?.key {
            return hit
        }
        let spacing: CGFloat = 8
        let columns = 3
        let local = CGPoint(x: point.x - gridFrame.minX, y: point.y - gridFrame.minY)
        let cell = (gridFrame.width - spacing * CGFloat(columns - 1)) / CGFloat(columns)
        guard cell > 1, gridFrame.width > 1 else { return nil }
        let col = min(columns - 1, max(0, Int(local.x / (cell + spacing))))
        let row = max(0, Int(local.y / (cell + spacing)))
        let index = row * columns + col
        guard cells.indices.contains(index) else { return nil }
        return cells[index].id
    }

    private func clearDrag() {
        draggedID = nil
        dragActiveArmed = false
        dragLocation = nil
        insideGrid = false
        touchOffset = .zero
        dragSize = .zero
    }
}

private struct DuplicateBorderPulse: View {
    let token: Int
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(color, lineWidth: 3)
            .opacity(on ? 1 : 0)
            .allowsHitTesting(false)
            .task(id: token) {
                guard token > 0 else {
                    on = false
                    return
                }
                if reduceMotion {
                    on = true
                    try? await Task.sleep(for: .milliseconds(900))
                    on = false
                    return
                }
                for _ in 0..<2 {
                    guard !Task.isCancelled else { break }
                    withAnimation(.easeInOut(duration: 0.42)) { on = true }
                    try? await Task.sleep(for: .milliseconds(480))
                    guard !Task.isCancelled else { break }
                    withAnimation(.easeInOut(duration: 0.42)) { on = false }
                    try? await Task.sleep(for: .milliseconds(420))
                }
                on = false
            }
    }
}

private struct LocalThumbView: View {
    let data: Data
    @State private var image: UIImage?

    init(data: Data) {
        self.data = data
        _image = State(initialValue: UIImage(data: data))
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.clear
            }
        }
        .onChange(of: data) { _, next in
            image = UIImage(data: next)
        }
    }
}

/// 格子触摸层：轻点预览，长按后才排序。手指一移动就让给外层 ScrollView，页面可以正常滑动。
private struct MediaCellTouchSurface: UIViewRepresentable {
    var reorderEnabled: Bool
    var onTap: () -> Void
    var onBegan: (CGPoint) -> Void
    var onChanged: (CGPoint) -> Void
    var onEnded: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> MediaCellTouchView {
        let view = MediaCellTouchView()
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: MediaCellTouchView, context: Context) {
        context.coordinator.parent = self
        view.coordinator = context.coordinator
        view.longPress.isEnabled = reorderEnabled
    }

    final class Coordinator {
        var parent: MediaCellTouchSurface
        init(parent: MediaCellTouchSurface) { self.parent = parent }
    }
}

private final class MediaCellTouchView: UIView, UIGestureRecognizerDelegate {
    weak var coordinator: MediaCellTouchSurface.Coordinator?
    let longPress = UILongPressGestureRecognizer()
    private let tap = UITapGestureRecognizer()
    private weak var lockedScroll: UIScrollView?
    private var reordering = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
        longPress.minimumPressDuration = 0.28
        longPress.allowableMovement = 18
        longPress.cancelsTouchesInView = false
        longPress.delegate = self
        longPress.addTarget(self, action: #selector(handleLongPress))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        tap.require(toFail: longPress)
        tap.addTarget(self, action: #selector(handleTap))
        addGestureRecognizer(longPress)
        addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { nil }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // 右上角留给移除按钮。
        let removeHole = CGRect(x: bounds.maxX - 44, y: 0, width: 44, height: 44)
        if removeHole.contains(point) { return false }
        return bounds.contains(point)
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil { unlockScroll() }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        otherGestureRecognizer is UIPanGestureRecognizer
    }

    @objc private func handleTap() {
        guard !reordering else { return }
        coordinator?.parent.onTap()
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: nil)
        switch gesture.state {
        case .began:
            reordering = true
            lockScroll()
            coordinator?.parent.onBegan(point)
        case .changed:
            guard reordering else { return }
            coordinator?.parent.onChanged(point)
        case .ended, .cancelled, .failed:
            let wasReordering = reordering
            reordering = false
            unlockScroll()
            if wasReordering { coordinator?.parent.onEnded() }
        default:
            break
        }
    }

    private func lockScroll() {
        let scroll = enclosingScrollView()
        lockedScroll = scroll
        scroll?.isScrollEnabled = false
    }

    private func unlockScroll() {
        lockedScroll?.isScrollEnabled = true
        lockedScroll = nil
    }

    private func enclosingScrollView() -> UIScrollView? {
        var current: UIView? = superview
        while let view = current {
            if let scroll = view as? UIScrollView { return scroll }
            current = view.superview
        }
        return nil
    }
}

/// 对齐安卓空态选图卡片：180h 圆角 28 softSurface + softOutline 描边，点按打开系统相册。
struct MediaPickEmptyCard: View {
    @Environment(\.mood) private var mood
    @Binding var cells: [MediaDraftCell]
    @Binding var pickerItems: [PhotosPickerItem]

    var body: some View {
        PhotosPicker(
            selection: $pickerItems,
            maxSelectionCount: max(1, mediaDraftMaxCount - cells.count),
            selectionBehavior: .ordered,
            matching: .any(of: [.images, .videos]),
            photoLibrary: .shared()
        ) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(mood.blush).frame(width: 56, height: 56)
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 28))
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
    }
}

/// 对齐安卓「继续添加（还可 N 项）」TextButton：图标 18 + 文案，soft 色。
struct MediaAddButton: View {
    @Environment(\.mood) private var mood
    @Binding var cells: [MediaDraftCell]
    @Binding var pickerItems: [PhotosPickerItem]

    private var remaining: Int { max(0, mediaDraftMaxCount - cells.count) }

    var body: some View {
        if remaining > 0 {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: remaining, selectionBehavior: .ordered, matching: .any(of: [.images, .videos]), photoLibrary: .shared()) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 18))
                    Text("继续添加（还可 \(remaining) 项）")
                        .font(.system(size: 15, weight: .medium))
                }
                .foregroundStyle(mood.soft)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// 选图导入放在创建页上，避免空态卡片或“继续添加”在占位预览出现后被卸掉，把导入一起取消。
@MainActor
func startPickedMediaImport(
    _ items: [PhotosPickerItem],
    cells: Binding<[MediaDraftCell]>,
    reset: Binding<[PhotosPickerItem]>,
    importing: Binding<Bool>,
    deduplicate: Bool,
    notices: NoticeCenter,
    onDuplicates: @escaping (Set<String>) -> Void
) {
    guard !items.isEmpty, !importing.wrappedValue else { return }
    importing.wrappedValue = true
    Task { @MainActor in
        defer { importing.wrappedValue = false }
        await appendPickedMedia(
            items,
            into: cells,
            reset: reset,
            deduplicate: deduplicate,
            notices: notices,
            onDuplicates: onDuplicates
        )
    }
}

/// 选图回批后加载并追加（受 20 项上限截断），对齐安卓 mergePicked / extras 逻辑。
@MainActor
private func appendPickedMedia(
    _ items: [PhotosPickerItem],
    into cells: Binding<[MediaDraftCell]>,
    reset: Binding<[PhotosPickerItem]>,
    deduplicate: Bool,
    notices: NoticeCenter,
    onDuplicates: (Set<String>) -> Void = { _ in }
) async {
    guard !items.isEmpty else { return }
    await ensurePhotoLibraryAccess()
    let room = max(0, mediaDraftMaxCount - cells.wrappedValue.count)
    var slots: [(item: PhotosPickerItem, id: UUID)] = []
    var skipped = 0
    var duplicateIDs: Set<String> = []
    var next = cells.wrappedValue
    for item in items.prefix(room) {
        let identifier = item.itemIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        if deduplicate, let identifier, !identifier.isEmpty,
           let match = next.first(where: { cell in
               if case .local(let pick) = cell {
                   return pick.sourceIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) == identifier
               }
               return false
           }) {
            skipped += 1
            duplicateIDs.insert(match.id)
            continue
        }
        let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) || $0.conforms(to: .video) }
        let placeholder = PickedMedia.placeholder(identifier: identifier, isVideo: isVideo)
        next.append(.local(placeholder))
        slots.append((item, placeholder.id))
    }
    cells.wrappedValue = next

    var failure: String?
    await withTaskGroup(of: PreparedPick.self) { group in
        var pending = slots.makeIterator()
        var running = 0
        func startNext() {
            guard running < 2, let slot = pending.next() else { return }
            running += 1
            group.addTask {
                do {
                    let pick = try await GalleryFile.prepare(slot.item) { thumbnail, isVideo in
                        await MainActor.run {
                            updatePreparingCell(cells, id: slot.id, thumbnail: thumbnail, isVideo: isVideo)
                        }
                    }
                    return PreparedPick(id: slot.id, pick: pick, message: nil)
                } catch {
                    let message = (error as? BackendError)?.message ?? "部分照片或视频无法读取，请重新选择"
                    return PreparedPick(id: slot.id, pick: nil, message: message)
                }
            }
        }
        startNext()
        startNext()
        for await result in group {
            running -= 1
            if Task.isCancelled {
                group.cancelAll()
                break
            }
            if let pick = result.pick {
                if let message = TimelineDraftStore.sizeProblem(pick) {
                    failure = message
                    removeCell(cells, id: result.id)
                } else if deduplicate, let matchID = await duplicateExistingID(cells, pick: pick, ignoring: result.id) {
                    skipped += 1
                    duplicateIDs.insert(matchID)
                    rememberIdentity(cells, id: matchID, from: pick)
                    removeCell(cells, id: result.id)
                } else {
                    replaceCell(cells, id: result.id, pick: pick)
                }
            } else {
                failure = result.message
                removeCell(cells, id: result.id)
            }
            startNext()
        }
    }
    if Task.isCancelled {
        cells.wrappedValue.removeAll { cell in
            if case .local(let pick) = cell { return !pick.ready }
            return false
        }
    }
    reset.wrappedValue = []
    if !duplicateIDs.isEmpty {
        onDuplicates(duplicateIDs)
    }
    if let failure {
        notices.error(failure)
    } else if skipped > 0 {
        notices.info("已过滤本次添加中重复的照片或视频（共\(skipped)项）")
    }
}

private struct PreparedPick: Sendable {
    let id: UUID
    let pick: PickedMedia?
    let message: String?
}

@MainActor
private func updatePreparingCell(_ cells: Binding<[MediaDraftCell]>, id: UUID, thumbnail: Data, isVideo: Bool) {
    guard let index = cells.wrappedValue.firstIndex(where: { $0.id == id.uuidString }),
          case .local(var pick) = cells.wrappedValue[index] else { return }
    pick.thumbnailJPEG = thumbnail
    pick.isVideo = isVideo
    cells.wrappedValue[index] = .local(pick)
}

@MainActor
private func replaceCell(_ cells: Binding<[MediaDraftCell]>, id: UUID, pick: PickedMedia) {
    guard let index = cells.wrappedValue.firstIndex(where: { $0.id == id.uuidString }) else { return }
    var ready = pick
    ready.id = id
    ready.ready = true
    if ready.sourceIdentifier?.isEmpty != false, case .local(let existing) = cells.wrappedValue[index] {
        ready.sourceIdentifier = existing.sourceIdentifier
    }
    cells.wrappedValue[index] = .local(ready)
}

@MainActor
func ensurePhotoLibraryAccess() async {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    guard status == .notDetermined else { return }
    _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
}

@MainActor
private func removeCell(_ cells: Binding<[MediaDraftCell]>, id: UUID) {
    cells.wrappedValue.removeAll { $0.id == id.uuidString }
}

@MainActor
private func duplicateExistingID(_ cells: Binding<[MediaDraftCell]>, pick: PickedMedia, ignoring id: UUID) async -> String? {
    for cell in cells.wrappedValue {
        guard case .local(var existing) = cell, existing.id != id else { continue }
        var changed = false
        if existing.contentDigest?.isEmpty != false {
            existing.contentDigest = try? existing.payload.digest()
            changed = true
        }
        if existing.thumbnailJPEG == nil, case .file(let file) = existing.payload, !existing.isVideo {
            existing.thumbnailJPEG = DisplayImageFit.previewJPEG(at: file.url)
            changed = true
        }
        if changed, let index = cells.wrappedValue.firstIndex(where: { $0.id == cell.id }) {
            cells.wrappedValue[index] = .local(existing)
        }
        if existing.matchesSelection(of: pick) { return cell.id }
    }
    return nil
}

@MainActor
private func rememberIdentity(_ cells: Binding<[MediaDraftCell]>, id: String, from pick: PickedMedia) {
    guard let index = cells.wrappedValue.firstIndex(where: { $0.id == id }),
          case .local(var existing) = cells.wrappedValue[index] else { return }
    if existing.sourceIdentifier?.isEmpty != false { existing.sourceIdentifier = pick.sourceIdentifier }
    if existing.sourceDigest?.isEmpty != false { existing.sourceDigest = pick.sourceDigest }
    if existing.contentDigest?.isEmpty != false { existing.contentDigest = pick.contentDigest }
    cells.wrappedValue[index] = .local(existing)
}

private struct DraftPreviewItem: Identifiable {
    let id = UUID()
    let url: URL?
    let image: UIImage?
    let localFile: LocalMediaFile?
    let isVideo: Bool

    init(cell: MediaDraftCell) {
        switch cell {
        case .remote(let part):
            isVideo = part.type == "video"
            url = URL(string: part.url.isEmpty ? (part.previewURL ?? "") : part.url)
            image = nil
            localFile = nil
        case .local(let pick):
            isVideo = pick.isVideo
            if case .file(let file) = pick.payload { localFile = file }
            else { localFile = nil }
            url = localFile?.url
            image = pick.thumbnailJPEG.flatMap { UIImage(data: $0) }
        }
    }
}

private struct DraftPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    let item: DraftPreviewItem
    @State private var fullImage: UIImage?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea().onTapGesture { dismiss() }
            Group {
                if item.isVideo, let url = item.url {
                    DraftVideoPlayer(url: url)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let image = fullImage ?? item.image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else if let url = item.url {
                    RemoteMediaImage(urlString: url.absoluteString, fit: .fit)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(16)
            .task(id: item.id) {
                guard !item.isVideo, let file = item.localFile else { return }
                let decoded = await Task.detached(priority: .userInitiated) {
                    withExtendedLifetime(file) { DisplayImageFit.thumbnail(at: file.url, longEdge: 3072) }
                }.value
                if !Task.isCancelled { fullImage = decoded }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.2), in: Circle())
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LoverPressStyle())
            .accessibilityLabel("关闭预览")
            .padding(16)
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
