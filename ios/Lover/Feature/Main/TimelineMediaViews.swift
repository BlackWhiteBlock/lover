import AVKit
import SwiftUI

private enum TimelineCardVariant {
    case single, duo, strip
}

private struct TimelineCardPlan: Identifiable {
    let item: MediaItem
    let variant: TimelineCardVariant
    let height: CGFloat
    var id: String { item.id }
}

private let timelineHeightBeat: [CGFloat] = [210, 240, 230, 180, 220, 250, 200, 215, 190]

private func timelinePlans(_ items: [MediaItem]) -> [TimelineCardPlan] {
    var previous: TimelineCardVariant?
    var previousHeight: CGFloat = 0
    return items.enumerated().map { index, item in
        let count = max(item.assets.count, item.cover == nil ? 0 : 1)
        let eligible: [TimelineCardVariant] = count <= 1
            ? [.single]
            : (count <= 3 ? [.duo, .single] : [.strip, .duo, .single])
        let preferred: TimelineCardVariant = count <= 1
            ? .single
            : (item.assets.contains(where: { $0.type == "video" }) ? .duo : (count >= 4 ? .strip : .duo))
        let variant = previous == preferred
            ? (eligible.first(where: { $0 != previous }) ?? preferred)
            : preferred
        var height = timelineHeightBeat[index % timelineHeightBeat.count]
        if item.caption.trimmingCharacters(in: .whitespacesAndNewlines).count > 50 {
            height = min(height + 20, 270)
        }
        if height == previousHeight {
            height = min(max(height + 20, 180), 270)
            if height == previousHeight { height += height >= 230 ? -30 : 30 }
        }
        previous = variant
        previousHeight = height
        return TimelineCardPlan(item: item, variant: variant, height: height)
    }
}

struct TimelineGalleryView: View {
    @Environment(\.mood) private var mood
    let media: [MediaItem]
    let hasMore: Bool
    let onMedia: (MediaItem) -> Void
    let onLoadMore: () async -> Void

    var body: some View {
        let featured = media.first
        let plans = timelinePlans(Array(media.dropFirst()))
        let left = plans.enumerated().compactMap { $0.offset.isMultiple(of: 2) ? $0.element : nil }
        let right = plans.enumerated().compactMap { !$0.offset.isMultiple(of: 2) ? $0.element : nil }

        VStack(spacing: 20) {
            if let featured {
                featuredCard(featured)
            }
            if !plans.isEmpty {
                HStack(alignment: .top, spacing: 12) {
                    planColumn(left)
                    planColumn(right).padding(.top, 40)
                }
            }
            if !media.isEmpty {
                Group {
                    if hasMore {
                        ProgressView()
                            .tint(mood.soft)
                            .task(id: media.count) { await onLoadMore() }
                    } else {
                        Text("没有更多时光记录")
                            .font(.system(size: 12))
                            .foregroundStyle(mood.stone)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func planColumn(_ plans: [TimelineCardPlan]) -> some View {
        LazyVStack(spacing: 12) {
            ForEach(plans) { plan in
                timelineCard(plan)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func timelineCard(_ plan: TimelineCardPlan) -> some View {
        switch plan.variant {
        case .single: singleCard(plan)
        case .duo: duoCard(plan)
        case .strip: stripCard(plan)
        }
    }

    private func featuredCard(_ item: MediaItem) -> some View {
        let assets = item.assets.sorted { $0.sortOrder < $1.sortOrder }
        return Button { onMedia(item) } label: {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    MediaThumb(part: item.cover)
                    LinearGradient(
                        colors: [.clear, .clear, .black.opacity(0.5)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.caption.isEmpty ? item.mediaDate : item.caption)
                            .font(.system(size: 20, design: .serif))
                            .lineLimit(2)
                        if let line = outingTimeLine(item) {
                            Text(line)
                                .font(.system(size: 10, weight: .light))
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    if item.assets.contains(where: { $0.type == "video" }) {
                        VideoBadge().padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                .frame(height: 195)

                HStack(spacing: 6) {
                    ForEach(Array(assets.prefix(4).enumerated()), id: \.element.id) { index, part in
                        ZStack {
                            MediaThumb(part: part)
                            if part.type == "video" { VideoScrim() }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 89)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .layoutPriority(index == 0 ? 1 : 0)
                    }
                    if assets.count > 4 {
                        ZStack {
                            MediaThumb(part: assets[4]).opacity(0.45)
                            Color.black.opacity(0.35)
                            Text("+\(assets.count - 4)").foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 89)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.mediaDate).lineLimit(2)
                        if assets.count > 1 { Text("\(assets.count) 张").opacity(0.6) }
                    }
                    .font(.system(size: 9))
                    .foregroundStyle(mood.stone.opacity(0.75))
                    .frame(width: 56)
                }
                .padding(8)
                .background(.white.opacity(0.72))
            }
            .frame(height: 300)
            .background(mood.blush)
            .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func singleCard(_ plan: TimelineCardPlan) -> some View {
        Button { onMedia(plan.item) } label: {
            ZStack(alignment: .bottomLeading) {
                MediaThumb(part: plan.item.cover)
                LinearGradient(colors: [.clear, .clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom)
                if plan.item.assets.contains(where: { $0.type == "video" }) {
                    VideoBadge().padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.item.caption.isEmpty ? "未命名时光" : plan.item.caption)
                        .font(.system(size: 14))
                        .lineLimit(2)
                    Text(plan.item.mediaDate).font(.system(size: 10)).opacity(0.55)
                }
                .foregroundStyle(.white)
                .padding(14)
            }
            .frame(height: plan.height)
            .background(mood.blush)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func duoCard(_ plan: TimelineCardPlan) -> some View {
        let assets = plan.item.assets.sorted { $0.sortOrder < $1.sortOrder }
        let top = assets.first
        let bottom = assets.count > 1 ? assets[1] : top
        return Button { onMedia(plan.item) } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .bottomLeading) {
                    MediaThumb(part: top)
                    LinearGradient(colors: [.black.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                    Text(plan.item.caption.isEmpty ? "未命名时光" : plan.item.caption)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                .frame(height: (plan.height - 4) * 0.6)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
                ZStack(alignment: .bottomTrailing) {
                    MediaThumb(part: bottom)
                    LinearGradient(colors: [.clear, .black.opacity(0.4)], startPoint: .top, endPoint: .bottom)
                    Text(plan.item.mediaDate)
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    if bottom?.type == "video" { VideoScrim(large: true) }
                }
                .frame(height: (plan.height - 4) * 0.4)
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28))
            }
            .frame(height: plan.height)
        }
        .buttonStyle(.plain)
    }

    private func stripCard(_ plan: TimelineCardPlan) -> some View {
        let assets = plan.item.assets.sorted { $0.sortOrder < $1.sortOrder }
        return Button { onMedia(plan.item) } label: {
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    MediaThumb(part: plan.item.cover)
                    LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
                    if plan.item.assets.contains(where: { $0.type == "video" }) { VideoBadge().padding(10) }
                }
                .frame(height: plan.height * 0.62)
                HStack(spacing: 6) {
                    ForEach(0..<2, id: \.self) { index in
                        let part = assets.dropFirst().dropFirst(index).first
                        ZStack {
                            MediaThumb(part: part)
                            if part?.type == "video" { VideoScrim() }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(mood.soft.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.item.caption.isEmpty ? "未命名时光" : plan.item.caption).lineLimit(2)
                        Text(plan.item.mediaDate).font(.system(size: 9)).opacity(0.45)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity, alignment: .bottomLeading)
                }
                .padding(6)
                .frame(height: plan.height * 0.38)
            }
            .frame(height: plan.height)
            .background(.white.opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct MediaThumb: View {
    @Environment(\.mood) private var mood
    let part: MediaAssetPart?

    var body: some View {
        RemoteMediaImage(
            urlString: part?.previewURL,
            cacheKey: part.map { "media-thumb-\($0.assetId)" }
        )
        .background(mood.blush)
        .clipped()
    }
}

struct RemoteMediaImage: View {
    @Environment(\.mood) private var mood
    let urlString: String?
    var cacheKey: String?
    var fit: ContentMode = .fill

    var body: some View {
        CachedSignedImage(urlString: urlString, cacheKey: cacheKey, fit: fit)
            .background { mediaPlaceholder }
    }

    private var mediaPlaceholder: some View {
        ZStack {
            mood.blush
            Image(systemName: "photo")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(mood.soft.opacity(0.45))
        }
    }
}

private struct VideoBadge: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 10))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(.white.opacity(0.28), in: Circle())
    }
}

private struct VideoScrim: View {
    var large = false
    var body: some View {
        ZStack {
            Color.black.opacity(0.22)
            Image(systemName: "play.fill")
                .font(.system(size: large ? 13 : 10))
                .foregroundStyle(.white)
                .frame(width: large ? 28 : 22, height: large ? 28 : 22)
                .background(.white.opacity(0.28), in: Circle())
        }
    }
}

struct MemoryDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @State var item: MediaItem
    @State private var full: MediaItem?
    @State private var lightboxTarget: MemoryLightboxTarget?
    @State private var editing = false
    @State private var deleted = false
    @State private var loadFailed = false

    private var pendingEdit: PendingMediaEdit? {
        guard let pending = repository.pendingMediaEdit, pending.mediaId == item.id else { return nil }
        return pending
    }
    private var shown: MediaItem { pendingEdit?.preview ?? full ?? item }
    private var assets: [MediaAssetPart] { shown.assets.sorted { $0.sortOrder < $1.sortOrder } }
    private var title: String {
        shown.caption.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n").first.map(String.init) ?? "我们的时光"
    }
    private var moodLabel: String {
        if assets.isEmpty { return "瞬间" }
        if assets.count > 1 { return "相册" }
        return assets[0].type == "video" ? "视频" : "照片"
    }
    private var uploaderName: String {
        guard let id = shown.uploaderId, !id.isEmpty else { return "我们" }
        let nickname = repository.session.members
            .first(where: { $0.id == id })?
            .nickname
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return nickname.isEmpty ? "TA" : nickname
    }

    var body: some View {
        ZStack {
            mood.background.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    content
                }
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .ignoresSafeArea(edges: .top)
        }
        .task { await loadDetail(markRead: true) }
        .navigationDestination(isPresented: $editing) {
            MediaComposeSheet(existing: shown, onDeleted: { deleted = true })
                .toolbar(.hidden, for: .navigationBar)
        }
        .onChange(of: editing) { _, active in
            guard !active else { return }
            if deleted { dismiss() }
            else if pendingEdit != nil { return }
            else { Task { await loadDetail(markRead: false) } }
        }
        .onChange(of: repository.mediaEditSaved) { _, saved in
            guard let saved, saved.id == item.id else { return }
            item = saved
            full = saved
            repository.mediaEditSaved = nil
            Task { await loadDetail(markRead: false) }
        }
        .fullScreenCover(item: $lightboxTarget) { target in
            if assets.indices.contains(target.index) {
                MediaLightbox(asset: assets[target.index])
            }
        }
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteMediaImage(urlString: assets.first?.previewURL)
                .frame(maxWidth: .infinity)
                .frame(height: UIScreen.main.bounds.height * 0.62)
                .clipped()
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.35), location: 0),
                    .init(color: .clear, location: 0.35),
                    .init(color: .black.opacity(0.25), location: 0.7),
                    .init(color: .black.opacity(0.5), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            LinearGradient(colors: [.clear, .clear, mood.background], startPoint: .top, endPoint: .bottom)
            HStack {
                glassButton(symbol: "chevron.left") { dismiss() }
                Spacer()
                glassButton(symbol: "pencil") {
                    if let pendingEdit {
                        notices.info(pendingEdit.failed ? "请先重试保存" : "正在保存，请稍候")
                    } else {
                        editing = true
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 54)
            .frame(maxHeight: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 12) {
                Text(moodLabel.uppercased())
                    .font(.system(size: 9, weight: .light))
                    .tracking(2)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.2), in: Capsule())
                    .overlay(Capsule().stroke(.white.opacity(0.2)))
                Text(title)
                    .font(.system(size: 30, design: .serif))
                    .lineLimit(3)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.bottom, 28)
        }
        .frame(height: UIScreen.main.bounds.height * 0.62)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let pendingEdit {
                mediaEditSaveBanner(pendingEdit)
            }
            HStack(spacing: 16) {
                Label(formatMemoryDate(shown.mediaDate), systemImage: "calendar")
                Text(uploaderName)
            }
            .font(.system(size: 12, weight: .light))
            .foregroundStyle(mood.stone.opacity(0.75))

            if loadFailed {
                Label("部分原图加载失败，已显示可用预览", systemImage: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(mood.stone)
            }

            if !shown.caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 20) {
                    Text(shown.caption)
                        .font(.system(size: 14, weight: .light))
                        .foregroundStyle(mood.stone.opacity(0.9))
                        .lineSpacing(6)
                    HStack(spacing: 8) {
                        Rectangle().fill(Color(hex: 0xFECDD3)).frame(width: 16, height: 1)
                        Text("只有我们知道").font(.system(size: 9, weight: .light)).tracking(3)
                        Rectangle().fill(Color(hex: 0xFFF1F2).opacity(0.7)).frame(height: 1)
                    }
                    .foregroundStyle(mood.stone.opacity(0.35))
                }
                .padding(24)
                .background(.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 32).stroke(Color(hex: 0xFFF1F2)))
            }

            if !assets.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("\(assets.count) 个瞬间")
                        .font(.system(size: 9, weight: .light))
                        .tracking(3)
                        .foregroundStyle(mood.stone.opacity(0.35))
                    memoryTile(assets[0], index: 0, ratio: 4 / 3, radius: 32, playSize: 56)
                    if assets.count > 1 {
                        HStack(alignment: .top, spacing: 12) {
                            memoryTile(assets[1], index: 1, ratio: 1, radius: 24, playSize: 40)
                            if assets.count > 2 {
                                memoryTile(assets[2], index: 2, ratio: 1, radius: 24, playSize: 40)
                            } else {
                                Color.clear
                                    .aspectRatio(1, contentMode: .fit)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    ForEach(Array(assets.dropFirst(3).enumerated()), id: \.element.id) { offset, asset in
                        memoryTile(asset, index: offset + 3, ratio: offset.isMultiple(of: 2) ? 16 / 9 : 4 / 3, radius: 28, playSize: 48)
                    }
                }
            }

            VStack(spacing: 12) {
                Rectangle().fill(Color(hex: 0xFFF1F2)).frame(width: 32, height: 1)
                Image(systemName: "heart.fill").foregroundStyle(mood.soft.opacity(0.35))
                Text("\(formatMemoryDate(shown.mediaDate)) · 永久珍藏")
                    .font(.system(size: 9, weight: .light))
                    .tracking(4)
                    .foregroundStyle(mood.stone.opacity(0.35))
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 40)
    }

    private func glassButton(symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.2), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.3)))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
    }

    private func memoryTile(
        _ asset: MediaAssetPart,
        index: Int,
        ratio: CGFloat,
        radius: CGFloat,
        playSize: CGFloat
    ) -> some View {
        Button {
            lightboxTarget = MemoryLightboxTarget(index: index)
        } label: {
            ZStack {
                RemoteMediaImage(urlString: asset.previewURL)
                    .allowsHitTesting(false)
                if asset.type == "video" {
                    Color.black.opacity(0.2)
                        .allowsHitTesting(false)
                    Image(systemName: "play.fill")
                        .foregroundStyle(.white)
                        .frame(width: playSize, height: playSize)
                        .background(.white.opacity(0.3), in: Circle())
                        .overlay(Circle().stroke(.white.opacity(0.35)))
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(ratio, contentMode: .fit)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private func mediaEditSaveBanner(_ pending: PendingMediaEdit) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pending.failed ? "没有保存" : "正在保存")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(pending.failed ? mood.error : mood.accent)
            if pending.failed {
                Text(pending.errorText.isEmpty ? "请重试，修改还留在这一页" : pending.errorText)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
                    .fixedSize(horizontal: false, vertical: true)
                Button("重试") { repository.retryMediaEdit(mediaId: pending.mediaId) }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .background(mood.accent, in: Capsule())
                    .buttonStyle(.plain)
            } else {
                ProgressView(value: pending.progress)
                    .tint(mood.accent)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color(hex: 0xFFF1F2)))
    }

    private func loadDetail(markRead: Bool) async {
        if markRead {
            await repository.markMediaRead(id: item.id)
        }
        if pendingEdit != nil { return }
        if let saved = repository.mediaEditSaved, saved.id == item.id {
            item = saved
            full = saved
            repository.mediaEditSaved = nil
        }
        let latest = repository.session.media.first(where: { $0.id == item.id }) ?? item
        let original = await repository.ensureOriginals(latest)
        guard pendingEdit == nil else { return }
        item = latest
        full = original
        loadFailed = original.assets.contains { $0.url.isEmpty }
    }
}

private struct MemoryLightboxTarget: Identifiable {
    let index: Int
    var id: Int { index }
}

private struct MediaLightbox: View {
    @Environment(\.dismiss) private var dismiss
    let asset: MediaAssetPart

    private var imageURL: String? {
        let original = asset.url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !original.isEmpty, asset.type != "video" { return original }
        return asset.previewURL
    }

    private var videoURL: URL? {
        let raw = asset.url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard asset.type == "video", !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.92).ignoresSafeArea().onTapGesture { dismiss() }
            if let url = videoURL {
                MemoryVideoPlayer(url: url)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                RemoteMediaImage(urlString: imageURL, fit: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(16)
                    .onTapGesture { dismiss() }
            }
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.2), in: Circle())
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LoverPressStyle())
            .accessibilityLabel("关闭预览")
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.top, 16)
            .padding(.leading, 20)
        }
    }
}

private struct MemoryVideoPlayer: View {
    let player: AVPlayer

    init(url: URL) {
        player = AVPlayer(url: url)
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

private func formatMemoryDate(_ raw: String) -> String {
    guard let date = dateFromDay(raw) else { return raw.replacingOccurrences(of: "-", with: ".") }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.dateFormat = "yyyy年M月d日"
    return formatter.string(from: date)
}

/// 邀约时光：约定 + 完成时间，一眼看到“什么时候约的、什么时候去的”（对齐安卓 outingTimeLine）。
func outingTimeLine(_ item: MediaItem) -> String? {
    guard item.origin == "outing" else { return nil }
    var parts: [String] = []
    if let meet = formatOutingMoment(item.outingMeetAt, withTime: true) { parts.append("约定 \(meet)") }
    if let done = formatOutingMoment(item.outingCompletedAt, withTime: false) { parts.append("完成 \(done)") }
    let line = parts.joined(separator: " · ")
    return line.isEmpty ? nil : line
}

func formatOutingMoment(_ iso: String?, withTime: Bool) -> String? {
    guard let iso, !iso.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    var date = formatter.date(from: iso)
    if date == nil {
        formatter.formatOptions = [.withInternetDateTime]
        date = formatter.date(from: iso)
    }
    guard let date else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    let month = calendar.component(.month, from: date)
    let day = calendar.component(.day, from: date)
    let dayText = "\(month)月\(day)日"
    if !withTime { return dayText }
    let hour = calendar.component(.hour, from: date)
    let minute = calendar.component(.minute, from: date)
    return String(format: "%@ %02d:%02d", dayText, hour, minute)
}
