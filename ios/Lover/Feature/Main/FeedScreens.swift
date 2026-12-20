import AVFoundation
import ImageIO
import Photos
import PhotosUI
import SwiftUI

struct PageHeader: View {
    @Environment(\.mood) private var mood
    var title: String
    var subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(mood.solo ? LoverFont.garamond(28) : .system(size: 28, weight: .semibold, design: .serif))
                .foregroundStyle(mood.accent.opacity(0.92))
            Text(subtitle.uppercased())
                .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .medium))
                .tracking(1.4)
                .foregroundStyle(mood.stone)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }
}

struct JourneyCard: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var onUnset: () -> Void = {}

    var body: some View {
        let session = repository.session
        let togetherUnset = !mood.solo && (session.needsTogetherDate || (session.togetherDate ?? "").isEmpty || session.lovingDays == nil)
        VStack(spacing: 8) {
            if mood.solo {
                Text("WAITING").font(.system(size: 11, weight: .medium)).tracking(1.2).foregroundStyle(mood.accent)
                Text("等待你的出现").font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(mood.accent.opacity(0.92))
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(waitingDaysSinceRegistration(session.user?.createdAt))")
                        .font(.system(size: 46, design: .serif))
                    Text("天").foregroundStyle(mood.stone)
                }
                Text("每一天，都是给未来的礼物").foregroundStyle(mood.stone)
            } else if togetherUnset {
                Text("Loving Journey").font(.system(size: 11, weight: .medium)).foregroundStyle(mood.accent)
                Text("还未设置在一起的时间").font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(mood.accent.opacity(0.92))
                Text("点击设置在一起的时间").foregroundStyle(mood.stone)
            } else {
                Text("Loving Journey").font(.system(size: 11, weight: .medium)).foregroundStyle(mood.accent)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(session.lovingDays ?? 0)").font(.system(size: 46, design: .serif))
                    Text("天").foregroundStyle(mood.stone)
                }
                Text("每一天，都算数").foregroundStyle(mood.stone)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(30)
        .background(
            LinearGradient(colors: [mood.blush, mood.peach.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 34, style: .continuous)
        )
        .overlay(alignment: .leading) {
            Image("LoverLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .rotationEffect(.degrees(-14))
                .opacity(0.28)
                .padding(.leading, 18)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 20)
        .contentShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .onTapGesture {
            if togetherUnset { onUnset() }
        }
    }
}

struct QuoteCard: View {
    @Environment(\.mood) private var mood
    var quote: DailyQuote?

    var body: some View {
        let fallback = mood.solo ? "把今天过成日记里值得留下的一页。" : "平凡的日子，因为有你，每一天都值得被记住。"
        let raw = quote?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let text = raw.isEmpty ? fallback : raw
        let italic = mood.solo && quoteLooksEnglish(text)
        VStack(alignment: .leading, spacing: 14) {
            Text("每日寄语").font(.system(size: 10, weight: .light)).tracking(4).foregroundStyle(mood.soft.opacity(0.8))
            Text(text)
                .font(italic ? .system(size: 16, weight: .light, design: .serif).italic() : .system(size: 14, weight: .light))
                .foregroundStyle(mood.stone.opacity(0.9))
                .lineSpacing(6)
            if let author = quote?.author?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
                Text("— \(author)").font(.system(size: 10, weight: .light)).tracking(2).foregroundStyle(mood.stone.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 12)
        .padding(24)
        .background(
            LinearGradient(colors: [mood.blush.opacity(0.95), mood.solo ? mood.softSurface : .white, mood.peach.opacity(mood.solo ? 0.55 : 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 40, style: .continuous)
        )
        .overlay(alignment: .topTrailing) {
            Text("“")
                .font(.system(size: 72, weight: .light, design: mood.solo ? .serif : .default))
                .foregroundStyle(mood.soft.opacity(0.14))
                .padding(.trailing, 8)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: mood.solo ? "feather" : "heart.fill")
                .font(.system(size: mood.solo ? 16 : 14))
                .foregroundStyle(mood.solo ? mood.accent.opacity(0.35) : mood.soft.opacity(0.28))
                .padding(16)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 20)
    }
}

func quoteLooksEnglish(_ text: String) -> Bool {
    let letters = text.filter(\.isLetter)
    guard !letters.isEmpty else { return false }
    let latin = letters.filter { $0.unicodeScalars.allSatisfy { $0.value < 0x80 } }.count
    let cjk = letters.filter { character in
        character.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }.count
    return latin > 0 && cjk == 0
}

private enum GlimpseSlide {
    case featured, vertical, horizontal
}

private struct GlimpseFractionModifier: ViewModifier, Animatable {
    var xFraction: CGFloat
    var yFraction: CGFloat
    var opacity: Double

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, Double> {
        get { AnimatablePair(AnimatablePair(xFraction, yFraction), opacity) }
        set {
            xFraction = newValue.first.first
            yFraction = newValue.first.second
            opacity = newValue.second
        }
    }

    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .visualEffect { view, proxy in
                view.offset(x: proxy.size.width * xFraction, y: proxy.size.height * yFraction)
            }
    }
}

private extension AnyTransition {
    static func glimpse(enterX: CGFloat = 0, enterY: CGFloat = 0, exitX: CGFloat = 0, exitY: CGFloat = 0) -> AnyTransition {
        let rest = GlimpseFractionModifier(xFraction: 0, yFraction: 0, opacity: 1)
        return .asymmetric(
            insertion: .modifier(
                active: GlimpseFractionModifier(xFraction: enterX, yFraction: enterY, opacity: 0),
                identity: rest
            ),
            removal: .modifier(
                active: GlimpseFractionModifier(xFraction: exitX, yFraction: exitY, opacity: 0),
                identity: rest
            )
        )
    }

    static func glimpse(_ slide: GlimpseSlide) -> AnyTransition {
        switch slide {
        case .featured:
            return .glimpse(enterX: 0.125, exitX: -0.1)
        case .vertical:
            return .glimpse(enterY: 0.2, exitY: -0.2)
        case .horizontal:
            return .glimpse(enterX: 1.0 / 6.0, exitX: -1.0 / 6.0)
        }
    }
}

struct GlimpseStrip: View {
    @Environment(\.mood) private var mood
    var media: [MediaItem]
    var onMedia: (MediaItem) -> Void
    var onAll: () -> Void
    @State private var featured = 0
    @State private var motionReady = false

    private var snapshots: [MediaItem] { Array(media.prefix(8)) }
    private var snapshotKey: String { snapshots.map(\.id).joined(separator: ",") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text("近期掠影")
                    .font(.system(size: 16, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(mood.accent.opacity(0.55))
                Spacer(minLength: 8)
                if !snapshots.isEmpty {
                    Button(action: onAll) {
                        Text("查看全部 →")
                            .font(.system(size: 11, weight: .light))
                            .tracking(1.5)
                            .foregroundStyle(mood.stone.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .zIndex(1)
            if snapshots.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "camera")
                        .font(.system(size: 42, weight: .light))
                        .foregroundStyle(mood.soft.opacity(0.55))
                    Text("还没有影像，存下第一个瞬间吧")
                        .font(.subheadline)
                        .foregroundStyle(mood.stone)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            } else {
                bento
            }
        }
        .padding(.horizontal, 20)
        .onChange(of: snapshotKey) { _, _ in
            motionReady = false
            featured = 0
        }
        .task(id: "\(snapshotKey)|\(featured)") {
            if !motionReady {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled else { return }
                motionReady = true
            }
            guard snapshots.count > 1 else { return }
            try? await Task.sleep(for: .seconds(7))
            guard !Task.isCancelled else { return }
            featured = (featured + 1) % snapshots.count
        }
    }

    private var rotated: [MediaItem] {
        guard !snapshots.isEmpty else { return [] }
        let start = featured % snapshots.count
        return Array(snapshots[start...]) + Array(snapshots[..<start])
    }

    private var motion: Animation? {
        motionReady ? .timingCurve(0.33, 0, 0.2, 1, duration: 0.92) : nil
    }

    @ViewBuilder
    private var bento: some View {
        let items = rotated
        let sideCount = min(2, max(0, items.count - 1))
        VStack(spacing: 10) {
            topRow(items, sideCount: sideCount)
                .frame(height: sideCount > 0 ? 230 : 210)
            if items.count > 3 {
                equalRow(items, from: 3, through: min(6, items.count), height: 110)
            }
            if items.count > 6 {
                bottomRow(items)
            }
        }
    }

    private func topRow(_ items: [MediaItem], sideCount: Int) -> some View {
        GeometryReader { geo in
            let gap: CGFloat = sideCount > 0 ? 10 : 0
            let sideWidth = sideCount > 0 ? (geo.size.width - gap) / 3 : 0
            let featuredWidth = geo.size.width - sideWidth - gap
            HStack(spacing: gap) {
                glimpseSlot(items[0], slide: .featured, large: true, showDate: true, radius: 32, showsDots: true)
                    .frame(width: featuredWidth, height: geo.size.height)
                if sideCount > 0 {
                    VStack(spacing: 10) {
                        ForEach(1...sideCount, id: \.self) { slot in
                            glimpseSlot(items[slot], slide: .vertical, large: false, showDate: false, radius: 24, showsDots: false)
                        }
                    }
                    .frame(width: sideWidth, height: geo.size.height)
                }
            }
        }
    }

    private func equalRow(_ items: [MediaItem], from start: Int, through end: Int, height: CGFloat) -> some View {
        let indexes = Array(start..<end)
        return GeometryReader { geo in
            let gap: CGFloat = indexes.count > 1 ? 10 : 0
            let width = (geo.size.width - gap * CGFloat(indexes.count - 1)) / CGFloat(indexes.count)
            HStack(spacing: gap) {
                ForEach(indexes, id: \.self) { slot in
                    glimpseSlot(items[slot], slide: .horizontal, large: false, showDate: false, radius: 24, showsDots: false)
                        .frame(width: width, height: geo.size.height)
                }
            }
        }
        .frame(height: height)
    }

    private func bottomRow(_ items: [MediaItem]) -> some View {
        let indexes = Array(6..<items.count)
        return GeometryReader { geo in
            let gap: CGFloat = indexes.count > 1 ? 10 : 0
            let weights = indexes.map { $0 == 7 ? CGFloat(2) : CGFloat(1) }
            let total = weights.reduce(0, +)
            let available = geo.size.width - gap * CGFloat(indexes.count - 1)
            HStack(spacing: gap) {
                ForEach(Array(indexes.enumerated()), id: \.element) { offset, slot in
                    glimpseSlot(items[slot], slide: .horizontal, large: false, showDate: false, radius: 24, showsDots: false)
                        .frame(width: available * weights[offset] / total, height: geo.size.height)
                }
            }
        }
        .frame(height: 100)
    }

    private func glimpseSlot(
        _ item: MediaItem,
        slide: GlimpseSlide,
        large: Bool,
        showDate: Bool,
        radius: CGFloat,
        showsDots: Bool
    ) -> some View {
        ZStack(alignment: .topTrailing) {
            Button { onMedia(item) } label: {
                ZStack {
                    glimpseThumb(item, large: large, showDate: showDate)
                        .id(item.id)
                        .transition(motionReady ? .glimpse(slide) : .identity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .animation(motion, value: item.id)
            }
            .buttonStyle(.plain)
            if showsDots, snapshots.count > 1 {
                pageDots
                    .padding(12)
            }
        }
        .background(mood.blush)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private var pageDots: some View {
        HStack(spacing: 4) {
            ForEach(snapshots.indices, id: \.self) { index in
                Button {
                    featured = index
                } label: {
                    Capsule()
                        .fill(Color.white.opacity(index == featured ? 0.9 : 0.4))
                        .frame(width: index == featured ? 14 : 5, height: 5)
                        .frame(width: index == featured ? 14 : 12, height: 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func glimpseThumb(_ item: MediaItem, large: Bool, showDate: Bool) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(urlString: item.cover?.previewURL, cacheKey: item.cover.map { "media-thumb-\($0.assetId)" })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            LinearGradient(colors: [.clear, .clear, .black.opacity(0.5)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.caption.nilIfEmpty ?? "未命名时光")
                    .font(.system(size: large ? 14 : 11, weight: .light))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if showDate {
                    Text(item.mediaDate)
                        .font(.system(size: 9, weight: .light))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.horizontal, large ? 14 : 10)
            .padding(.vertical, large ? 12 : 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(mood.blush)
    }
}

struct RemoteImage: View {
    var urlString: String?
    var cacheKey: String?
    var onLoad: ((Bool) -> Void)?

    init(urlString: String?, cacheKey: String? = nil, onLoad: ((Bool) -> Void)? = nil) {
        self.urlString = urlString
        self.cacheKey = cacheKey
        self.onLoad = onLoad
    }

    var body: some View {
        CachedSignedImage(urlString: urlString, cacheKey: cacheKey, fit: .fill, onLoad: onLoad)
    }
}

private struct UnreadMemoryButton: View {
    @Environment(\.mood) private var mood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var count: Int
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: count == 0 || reduceMotion || scenePhase != .active)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let wave = time.truncatingRemainder(dividingBy: 2.2) / 2.2
            let bounce = time.truncatingRemainder(dividingBy: 4)
            ZStack(alignment: .topTrailing) {
                ZStack {
                    if count > 0, !reduceMotion {
                        Circle().stroke(mood.soft.opacity(0.4 * (1 - wave)), lineWidth: 1)
                            .frame(width: 26, height: 26).scaleEffect(1 + wave * 0.7)
                        Circle().fill(mood.soft.opacity(0.7)).frame(width: 3, height: 3)
                            .offset(x: 18 * cos(time * 2 * .pi / 3.5), y: 18 * sin(time * 2 * .pi / 3.5))
                    }
                    Circle()
                        .stroke(count > 0 ? mood.soft.opacity(0.35) : mood.stone.opacity(0.45), lineWidth: count > 0 ? 0.8 : 1.2)
                        .background(count > 0 ? mood.soft.opacity(0.18) : Color.clear, in: Circle())
                        .frame(width: 26, height: 26)
                    Image(systemName: count > 0 ? "heart.fill" : "heart")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(count > 0 ? mood.soft : mood.stone)
                }
                .frame(width: 40, height: 40)
                .offset(y: reduceMotion || count == 0 ? 0 : bounce < 0.8 ? -4 * sin(bounce / 0.8 * .pi) : 0)
                if count > 0 {
                    Text(count > 9 ? "9+" : "\(count)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 14)
                        .background(mood.soft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .offset(x: 6, y: 2)
                }
            }
            .frame(width: 48, height: 48)
            }
        }
        .buttonStyle(LoverPressStyle())
        .padding(.trailing, 10)
        .accessibilityLabel(count > 0 ? "未读时光 \(count)" : "未读时光")
    }
}

struct TimelinePage: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var onMedia: (MediaItem) -> Void
    var onUnread: () -> Void
    @State private var memory: PendingOutingMemory?

    var body: some View {
        let solo = !repository.session.linked
        VStack(alignment: .leading, spacing: 8) {
                HStack {
                    PageHeader(title: solo ? "时光" : "相爱时光", subtitle: solo ? "Quiet Moments" : "Visual Memories")
                    if !solo {
                        UnreadMemoryButton(count: repository.session.mediaUnread, action: onUnread)
                    }
                }
                if !repository.session.mediaYears.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            yearChip(nil, title: "全部")
                            ForEach(repository.session.mediaYears, id: \.self) { year in
                                yearChip(year, title: "\(year)年")
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .zIndex(2)
                }
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                if !repository.pendingMediaUploads.isEmpty {
                    VStack(spacing: 12) {
                        ForEach(repository.pendingMediaUploads) { upload in
                            PendingMediaUploadCard(upload: upload)
                        }
                    }
                    .padding(.horizontal, 16)
                    .id("timeline-uploads")
                }
                ForEach(repository.session.pendingOutingMemories.filter { !$0.mediaItemId.isEmpty }) { item in
                    Button { memory = item } label: {
                        PendingOutingCardView(item: item)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                }
                if repository.session.media.isEmpty &&
                    repository.session.pendingOutingMemories.isEmpty &&
                    repository.pendingMediaUploads.isEmpty {
                    if repository.mediaLoading {
                        ProgressView()
                            .tint(mood.soft)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 38)
                    } else if let error = repository.mediaLoadError {
                        VStack(spacing: 12) {
                            Image(systemName: "exclamationmark.circle")
                                .font(.system(size: 36, weight: .light))
                                .foregroundStyle(mood.soft)
                            Text(error).foregroundStyle(mood.stone)
                            Button("重新加载") {
                                Task { await repository.refreshMedia(year: repository.mediaYear) }
                            }
                            .foregroundStyle(mood.accent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 42, weight: .light))
                                .foregroundStyle(mood.soft.opacity(0.55))
                            Text(repository.mediaYear != nil ? "这一年还没有时光记录" : (solo ? "选择照片或视频，记录这一刻" : "选择照片或视频，记录共同的故事"))
                                .foregroundStyle(mood.stone)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                    }
                }
                if !repository.session.media.isEmpty {
                    TimelineGalleryView(
                        media: repository.session.media,
                        hasMore: repository.mediaHasMore,
                        onMedia: onMedia,
                        onLoadMore: { await repository.loadMoreMedia() }
                    )
                }
            }
            .padding(.bottom, 24)
            }
            .onChange(of: repository.pendingMediaUploads.first?.id) { _, id in
                guard id != nil else { return }
                withAnimation(.easeOut(duration: 0.35)) {
                    proxy.scrollTo("timeline-uploads", anchor: .top)
                }
            }
            }
        }
        .fullScreenCover(item: $memory) { item in
            MemoryComposeSheet(memory: item)
        }
    }

    private func yearChip(_ year: Int?, title: String) -> some View {
        let on = repository.mediaYear == year
        return LoverEditorChip(label: title, selected: on) {
            Task { await repository.refreshMedia(year: year) }
        }
    }
}

/// 待完成邀约卡——对齐安卓 PendingOutingCard：有地点照片时用照片背景 + 暖暗渐变 + 白字；
/// 无照片（或加载失败）时回退到 blush 底 + accent/soft/stone 文字。
/// CachedSignedImage 无加载完成回调，故直接用 SignedImageCache 加载并自持 photoLoaded 语义。
private struct PendingOutingCardView: View {
    @Environment(\.mood) private var mood
    let item: PendingOutingMemory
    @State private var photo: UIImage?

    var body: some View {
        let url = item.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasPhoto = !url.isEmpty
        let onPhoto = hasPhoto && photo != nil
        let meta = [item.mediaDate, item.area].filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 6) {
            Text("待完成 · 邀约")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(onPhoto ? Color.white.opacity(0.78) : mood.soft)
            Text(item.placeName)
                .font(.system(size: 24, weight: .regular, design: .serif))
                .foregroundStyle(onPhoto ? Color.white : mood.accent)
            if !meta.isEmpty {
                Text(meta)
                    .font(.system(size: 15))
                    .foregroundStyle(onPhoto ? Color.white.opacity(0.7) : mood.stone)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .background {
            ZStack {
                if hasPhoto, let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    hasPhoto ? Color.white : mood.blush
                }
                if onPhoto {
                    LinearGradient(
                        colors: [Color.black.opacity(0.22), Color(hex: 0x4A2A32).opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .task(id: item.imageUrl) {
            guard hasPhoto else { photo = nil; return }
            photo = await SignedImageCache.shared.load(urlString: item.imageUrl, cacheKey: "pending-outing-\(item.id)")
        }
    }
}

private struct PendingMediaUploadCard: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    let upload: PendingMediaUpload
    @State private var preview: UIImage?

    var body: some View {
        ZStack {
            if let preview {
                Image(uiImage: preview).resizable().scaledToFill()
            } else {
                mood.blush
            }
            if upload.failed {
                Color.black.opacity(0.46)
                VStack(spacing: 8) {
                    Text("没有存下")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                    if !upload.errorText.isEmpty {
                        Text(upload.errorText)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.86))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    HStack(spacing: 18) {
                        Button("重试") { repository.retryMediaUpload(id: upload.id) }
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .background(.white.opacity(0.18), in: Capsule())
                        Button("放弃") { repository.abandonMediaUpload(id: upload.id) }
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 28)
            } else {
                UploadWash(progress: upload.progress)
            }
            VStack {
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text(upload.caption.isEmpty ? upload.mediaDate : upload.caption)
                        .font(.system(size: 18, design: .serif))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if !upload.caption.isEmpty {
                        Text(upload.mediaDate)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 188)
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .onAppear {
            if preview == nil {
                preview = UIImage(data: upload.previewData)
            }
        }
    }
}

/// 进度渐变按帧推进，避免每次上报都重新起一段动画，看起来一顿一顿。
private struct UploadWash: View {
    var progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.04

    var body: some View {
        UploadWashFill(progress: shown)
            .onAppear { shown = clamped(progress) }
            .onChange(of: progress) { _, next in
                let target = clamped(next)
                guard abs(target - shown) >= 0.004 else { return }
                if reduceMotion {
                    shown = target
                } else {
                    withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.52)) {
                        shown = target
                    }
                }
            }
    }

    private func clamped(_ value: Double) -> Double {
        min(max(value, 0.04), 1)
    }
}

private struct UploadWashFill: View, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Rectangle()
            .fill(LinearGradient(stops: uploadWashStops(progress), startPoint: .leading, endPoint: .trailing))
    }
}

private func uploadWashStops(_ progress: Double) -> [Gradient.Stop] {
    let lead = min(max(progress, 0.04), 1)
    let glow = Color(hex: 0xFFD6DE).opacity(0.78)
    let dim = Color(hex: 0x4A2A32).opacity(0.42)
    let before = max(lead - 0.16, 0)
    let after = min(lead + 0.08, 1)
    var stops: [Gradient.Stop] = []
    func add(_ at: Double, _ color: Color) {
        let pos = min(max(at, 0), 1)
        if let last = stops.last, pos <= last.location + 0.001 { return }
        stops.append(.init(color: color, location: pos))
    }
    add(0, .clear)
    add(before, .clear)
    add(lead, glow)
    add(after, dim)
    add(1, dim)
    return stops
}

struct AnniversaryPage: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var openCreate: Binding<Bool>
    @State private var editing: Anniversary?

    var body: some View {
        let solo = !repository.session.linked
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: solo ? "纪念日" : "爱的纪念日", subtitle: solo ? "Gentle Dates" : "Eternal Dates")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                if repository.session.anniversaries.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "calendar")
                            .font(.system(size: 42, weight: .light))
                            .foregroundStyle(mood.soft.opacity(0.55))
                        Text("把重要的日子珍藏在这里").foregroundStyle(mood.stone)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                }
                ForEach(repository.session.anniversaries) { item in
                    AnniversaryCard(item: item) { editing = item }
                }
                Button { openCreate.wrappedValue = true } label: {
                    Label("添加新的纪念日", systemImage: "plus")
                        .font(.system(size: 13))
                        .foregroundStyle(mood.soft)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(mood.softSurface.opacity(0.35), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(mood.soft.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [10, 8]))
                        }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
            }
            .padding(.bottom, 24)
            }
        }
        .fullScreenCover(isPresented: openCreate) {
            AnniversaryEditor(item: nil)
        }
        .navigationDestination(isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            if let editing { AnniversaryEditor(item: editing).toolbar(.hidden, for: .navigationBar) }
        }
    }
}

private enum LetterHistoryFilter: String, CaseIterable {
    case all = "全部"
    case received = "收到"
    case sent = "寄出"
    case capsule = "时间胶囊"

    var apiValue: String {
        switch self {
        case .all: return "all"
        case .received: return "received"
        case .sent: return "sent"
        case .capsule: return "capsule"
        }
    }
}

private struct AnniversaryCard: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var item: Anniversary
    var onOpen: () -> Void
    @State private var coverURL: String?

    var body: some View {
        Button(action: onOpen) {
            ZStack(alignment: .leading) {
                LinearGradient(
                    colors: [mood.blush, mood.peach.opacity(0.6)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                if let coverURL {
                    CachedSignedImage(
                        urlString: coverURL,
                        cacheKey: item.coverAssetId.map { "anniversary-cover-\($0)" }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                LinearGradient(
                    colors: [.black.opacity(0.45), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                VStack(alignment: .leading) {
                    Text(item.type == "milestone" ? "里程碑" : "年度纪念")
                        .font(.system(size: 10))
                        .tracking(1.2)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.2), in: Capsule())
                    Spacer()
                    Text(item.title)
                        .font(.system(size: 22, weight: .regular, design: .serif))
                        .foregroundStyle(.white)
                    Text(item.date)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.7))
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("还有").font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                        Text(item.countdown?.reached == true ? "✓" : item.countdown.map { "\($0.days)" } ?? "—")
                            .font(.system(size: 28, design: .serif))
                            .foregroundStyle(.white)
                        Text(item.countdown?.reached == true ? "已达成" : "天")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.top, 4)
                }
                .padding(24)
            }
            .frame(height: 192)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .task(id: item.coverAssetId) {
            if let assetId = item.coverAssetId {
                coverURL = await repository.anniversaryCoverURL(assetId: assetId)
            } else {
                coverURL = nil
            }
        }
    }
}

struct LettersPage: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var onLetter: (Letter) -> Void

    var body: some View {
        let solo = !repository.session.linked
        VStack(alignment: .leading, spacing: 8) {
                PageHeader(title: solo ? "为爱信封" : "爱的信封", subtitle: solo ? "Letters to Love" : "Secret Letters")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LetterHistoryFilter.allCases, id: \.self) { option in
                            let selected = selectedFilter == option
                            LoverEditorChip(label: option.rawValue, selected: selected) {
                                Task { await selectFilter(option) }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .fixedSize(horizontal: false, vertical: true)
                .zIndex(2)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                if repository.session.letters.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: selectedFilter == .all ? "envelope.badge" : "line.3.horizontal.decrease.circle")
                            .font(.system(size: 42, weight: .light))
                            .foregroundStyle(mood.soft.opacity(0.55))
                        Text(selectedFilter == .all ? "给 TA 写第一封信吧" : "这里还没有符合条件的信件")
                            .foregroundStyle(mood.stone)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                }
                ForEach(repository.session.letters) { letter in
                    LetterHistoryCard(letter: letter, viewerId: repository.session.user?.id) {
                        onLetter(letter)
                    }
                }
                }
                .padding(.bottom, 24)
            }
        }
    }

    private var selectedFilter: LetterHistoryFilter {
        LetterHistoryFilter.allCases.first { $0.apiValue == repository.letterHistoryFilter } ?? .all
    }

    private func selectFilter(_ filter: LetterHistoryFilter) async {
        guard selectedFilter != filter else { return }
        do {
            try await repository.refreshLetters(filter: filter.apiValue)
        } catch {
            notices.error((error as? BackendError)?.message ?? "筛选失败")
        }
    }
}

struct ProfilePage: View {
    @Environment(\.mood) private var mood
    @Environment(\.openURL) private var openURL
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var onAcceptedBind: (Bool) -> Void
    @State private var showBind = false
    @State private var showEdit = false
    @State private var showAvatar = false
    @State private var confirm: String?
    @State private var showRelation = false
    @State private var reason = ""
    private enum AboutPage: String, Identifiable {
        case terms, privacy, feedback, account
        var id: String { rawValue }
    }
    @State private var aboutPage: AboutPage?
    @State private var termsURL = AppConfig.apiBaseURL.appendingPathComponent("legal").appendingPathComponent("terms")
    @State private var privacyURL = AppConfig.apiBaseURL.appendingPathComponent("legal").appendingPathComponent("privacy")

    var body: some View {
        let session = repository.session
        let partner = session.members.first { $0.id != session.user?.id }
        let hasPartner = session.linked && partner != nil
        let solo = !session.linked
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: solo ? "我的小宇宙" : "我们的小宇宙", subtitle: solo ? "My Soft World" : "Our Private World")
                coupleCard(session: session, partner: partner, hasPartner: hasPartner, solo: solo)
                    .padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 22) {
                    settingsGroup("账号") {
                        settingsLine("账号", value: maskedPhone.isEmpty ? "未记录" : maskedPhone) {
                            aboutPage = .account
                        }
                    }
                    settingsGroup("关于 Lover") {
                        settingsLine("用户协议") { aboutPage = .terms }
                        settingsLine("隐私政策", divided: true) { aboutPage = .privacy }
                        settingsLine("意见反馈", divided: true) { aboutPage = .feedback }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
                if hasPartner, let pending = session.pendingUnbinding {
                    if pending.requestedBy == session.user?.id {
                        Text("你提出了分开，还在等对方。在那之前，你们还在一起。")
                            .foregroundStyle(mood.stone)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                        Button("收回这个申请") { confirm = "cancel" }
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(mood.stone)
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("对方提起了分开")
                                .font(.system(size: 22, design: .serif))
                            Text("你还没有点头。点头之后，时光、信件和纪念日都还留着，但你们谁也打不开了。")
                                .foregroundStyle(mood.stone)
                            Button("我们继续") {
                                Task { await rejectUnbind() }
                            }
                            .buttonStyle(LoverPrimaryButtonStyle())
                            Button("若也决定分开") { confirm = "confirm" }
                                .frame(maxWidth: .infinity)
                                .foregroundStyle(mood.stone)
                        }
                        .padding(22)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(mood.blush, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                }
                Text("版本 \(versionName)")
                    .font(.footnote)
                    .foregroundStyle(mood.stone.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                Button("苏ICP备2026092513号-7A") {
                    if let url = URL(string: "https://beian.miit.gov.cn/") {
                        openURL(url)
                    }
                }
                .buttonStyle(.plain)
                .font(.footnote)
                .foregroundStyle(mood.stone.opacity(0.72))
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
                Color.clear.frame(height: 12)
            }
        }
        .sheet(isPresented: $showBind) {
            PhoneBindSheet()
        }
        .sheet(isPresented: $showAvatar) {
            AvatarEditSheet(
                nickname: session.user?.nickname ?? "我",
                currentAvatarUrl: session.user?.avatarUrl
            ) { data in
                let saved = await run { try await repository.updateAvatar(data: data) }
                if saved { notices.success("头像已更新") }
                return saved
            }
        }
        .sheet(isPresented: $showEdit) {
            if hasPartner {
                CoupleCardEditSheet(
                    initialName: session.spaceName?.nilIfEmpty ?? "我们的小宇宙",
                    initialTogetherDate: session.togetherDate,
                    currentCoverUrl: session.user?.coupleCoverUrl
                ) { name, date, cover, clear in
                    await saveCoupleCard(name: name, date: date, cover: cover, clear: clear)
                }
            } else {
                PersonalCardEditSheet(
                    initialName: session.spaceName?.nilIfEmpty ?? (solo ? "我的小宇宙" : "我们的小宇宙"),
                    currentAvatarUrl: session.user?.avatarUrl,
                    solo: solo
                ) { name, avatar in
                    await savePersonalCard(name: name, avatar: avatar)
                }
            }
        }
        .fullScreenCover(isPresented: $showRelation) {
            LeaveRelationshipPage(reason: $reason) { note in
                await sendLeave(note)
            }
        }
        .alert(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            if confirm == "cancel" {
                Button("先留着", role: .cancel) { confirm = nil }
                Button("收回申请") {
                    let action = confirm
                    Task { await confirmAction(action) }
                }
            } else if confirm == "confirm" {
                Button("我们继续") { Task { await rejectUnbind() } }
                Button("答应分开", role: .destructive) {
                    let action = confirm
                    Task { await confirmAction(action) }
                }
            } else if confirm == "delete" {
                Button("取消", role: .cancel) { confirm = nil }
                Button("注销", role: .destructive) {
                    let action = confirm
                    Task { await confirmAction(action) }
                }
            } else if confirm == "delete-blocked" {
                Button("知道了", role: .cancel) { confirm = nil }
            } else {
                Button("取消", role: .cancel) { confirm = nil }
                Button("确认") {
                    let action = confirm
                    Task { await confirmAction(action) }
                }
            }
        } message: {
            Text(confirmMessage)
        }
        .fullScreenCover(item: $aboutPage) { page in
            switch page {
            case .terms:
                LegalDocumentPage(title: "用户协议", url: termsURL)
            case .privacy:
                LegalDocumentPage(title: "隐私政策", url: privacyURL)
            case .feedback:
                FeedbackPage()
            case .account:
                AccountSettingsPage(phone: maskedPhone)
            }
        }
        .task { await loadLegalLinks() }
    }

    @ViewBuilder
    private func coupleCard(session: SessionStore, partner: CoupleMember?, hasPartner: Bool, solo: Bool) -> some View {
        let spaceName = session.spaceName?.nilIfEmpty ?? (solo ? "我的小宇宙" : "我们的小宇宙")
        let meName = session.user?.nickname.nilIfEmpty ?? "我"
        if let invite = session.incomingBinds.first(where: { !$0.id.isEmpty }) {
            IncomingCoupleCard(
                spaceName: spaceName,
                meNickname: meName,
                meAvatarUrl: session.user?.avatarUrl,
                inviterNickname: invite.requesterNickname,
                inviterAvatarUrl: invite.requesterAvatarUrl,
                inviterLabel: bindInviterLabel(invite.requesterNickname, invite.requesterPhone),
                onEdit: { showEdit = true },
                onMeAvatarClick: { showAvatar = true },
                onAccept: { Task { await acceptBind(invite) } },
                onReject: { Task { await run { try await repository.rejectBind(id: invite.id) } } }
            )
        } else if !hasPartner {
            let outgoing = session.outgoingBind.flatMap { $0.id.isEmpty ? nil : $0 }
            EmptyCoupleCard(
                spaceName: spaceName,
                meNickname: meName,
                meAvatarUrl: session.user?.avatarUrl,
                outgoing: outgoing,
                onEdit: { showEdit = true },
                onMeAvatarClick: { showAvatar = true },
                onBind: { showBind = true },
                onCancelOutgoing: outgoing.map { bind in
                    { Task { await run { try await repository.cancelBind(id: bind.id) } } }
                }
            )
        } else if let partner {
            BoundCoupleCard(
                spaceName: spaceName,
                togetherDate: session.togetherDate,
                lovingDays: session.lovingDays,
                meNickname: meName,
                meAvatarUrl: session.user?.avatarUrl,
                partnerNickname: partner.nickname,
                partnerAvatarUrl: partner.avatarUrl,
                coupleCoverUrl: session.user?.coupleCoverUrl,
                onEdit: { showEdit = true },
                onMeAvatarClick: { showAvatar = true }
            )
        }
    }

    private func savePersonalCard(name: String, avatar: Data?) async -> Bool {
        let saved = await run {
            try await repository.updateSpaceName(name)
            if let avatar { try await repository.updateAvatar(data: avatar) }
        }
        if saved { notices.success("已保存") }
        return saved
    }

    private func saveCoupleCard(name: String, date: String?, cover: Data?, clear: Bool) async -> Bool {
        let saved = await run {
            try await repository.updateSpaceName(name)
            if let date { try await repository.updateTogetherDate(date) }
            if clear {
                try await repository.updateCoupleCover(data: nil, clear: true)
            } else if let cover {
                try await repository.updateCoupleCover(data: cover, clear: false)
            }
        }
        if saved { notices.success("已保存") }
        return saved
    }

    private var maskedPhone: String {
        let digits = (repository.session.user?.phone ?? "").filter(\.isNumber)
        guard digits.count >= 7 else { return digits.isEmpty ? "未记录" : digits }
        return "\(digits.prefix(3))****\(digits.suffix(4))"
    }

    private var versionName: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private func loadLegalLinks() async {
        guard let links = try? await repository.legalLinks() else { return }
        if let terms = URL(string: links.termsUrl), links.termsUrl.hasPrefix("http") {
            termsURL = terms
        }
        if let privacy = URL(string: links.privacyUrl), links.privacyUrl.hasPrefix("http") {
            privacyURL = privacy
        }
    }

    private func settingsGroup<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(mood.stone)
                .padding(.leading, 6)
            VStack(spacing: 0) {
                content()
            }
            .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(mood.softOutline.opacity(0.45), lineWidth: 1)
            }
        }
    }

    private func settingsLine(
        _ title: String,
        value: String = "",
        divided: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            if divided {
                Rectangle()
                    .fill(mood.softOutline.opacity(0.7))
                    .frame(height: 1)
                    .padding(.horizontal, 16)
            }
            Button(action: action) {
                HStack(spacing: 8) {
                    Text(title).foregroundStyle(mood.ink)
                    Spacer(minLength: 8)
                    if !value.isEmpty {
                        Text(value).font(.footnote).foregroundStyle(mood.stone)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(mood.stone.opacity(0.45))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var confirmTitle: String {
        switch confirm {
        case "confirm": return "确定要答应分开吗"
        case "cancel": return "收回分开的申请？"
        case "delete", "delete-blocked": return "注销账号？"
        default: return "确认退出？"
        }
    }

    private var confirmMessage: String {
        switch confirm {
        case "confirm": return "点头之后就不能撤回。这些日子会留下，但你们都无法再查看。如果还想走下去，就选择继续。"
        case "cancel": return "收回之后，对方就不会再被问到。你们还是现在这样。"
        case "delete-blocked": return "还在一段关系里。请先解除关系，再注销账号。"
        case "delete": return "注销后，这个账号和个人时光、信件都会被删除，无法恢复。"
        default: return "退出后可再次使用手机号登录。"
        }
    }

    /// action 必须在按钮闭包里同步捕获：alert 收起会先把 confirm 置 nil，Task 里再读就丢了。
    private func confirmAction(_ action: String?) async {
        confirm = nil
        await run {
            switch action {
            case "confirm":
                if let id = repository.session.pendingUnbinding?.id { try await repository.confirmUnbinding(id: id) }
            case "cancel":
                if let id = repository.session.pendingUnbinding?.id { try await repository.cancelUnbinding(id: id) }
            case "logout": await repository.logout()
            case "delete": try await repository.deleteAccount()
            default: break
            }
        }
    }

    private func sendLeave(_ note: String) async -> Bool {
        await run { try await repository.requestUnbinding(reason: note.nilIfEmpty) }
    }

    private func rejectUnbind() async {
        confirm = nil
        guard let id = repository.session.pendingUnbinding?.id else { return }
        await run { try await repository.cancelUnbinding(id: id) }
    }

    private func acceptBind(_ invite: IncomingBind) async {
        do {
            try await repository.acceptBind(id: invite.id)
            notices.success("绑定成功")
            onAcceptedBind(repository.session.needsTogetherDate)
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
        }
    }

    @discardableResult
    private func run(_ work: () async throws -> Void) async -> Bool {
        do {
            try await work()
            return true
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
            return false
        }
    }
}

private struct AccountSettingsPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    let phone: String
    @State private var confirm: String?
    @State private var showRelation = false
    @State private var showChangePhone = false
    @State private var reason = ""

    private var hasPartner: Bool { repository.session.linked }
    private var pendingMine: Bool {
        guard let pending = repository.session.pendingUnbinding else { return false }
        return pending.requestedBy == repository.session.user?.id
    }
    private var pendingTheirs: Bool {
        guard let pending = repository.session.pendingUnbinding else { return false }
        return pending.requestedBy != repository.session.user?.id
    }

    var body: some View {
        GeometryReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").foregroundStyle(mood.accent)
                            .frame(width: 48, height: 48)
                    }
                    Text("账号").font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(mood.accent)
                    Spacer()
                }
                Text("手机号").font(.footnote).foregroundStyle(mood.stone)
                Text(phone).font(.title2)
                Button { showChangePhone = true } label: {
                    settingLine("iphone", "修改手机号", "先验证当前号码，再验证新号码")
                }
                .buttonStyle(.plain)
                Text("登录").font(.title3).padding(.top, 8)
                Button {
                    confirm = "logout"
                } label: {
                    settingLine("rectangle.portrait.and.arrow.right", "退出登录", "退出后可用手机号再次进入")
                }
                .buttonStyle(.plain)
                Spacer(minLength: 48)
                VStack(spacing: 12) {
                if pendingTheirs {
                    Text("对方提起了分开。")
                        .font(.footnote)
                        .foregroundStyle(mood.stone)
                        .frame(maxWidth: .infinity)
                    Button("我们继续") { Task { await keepTogether() } }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(mood.stone)
                    Button("若也决定分开") { confirm = "confirm" }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(mood.stone.opacity(0.72))
                } else if pendingMine {
                    Text("你提出了分开，还在等对方。")
                        .font(.footnote)
                        .foregroundStyle(mood.stone)
                        .frame(maxWidth: .infinity)
                    Button("收回这个申请") { confirm = "cancel" }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(mood.stone)
                } else if hasPartner {
                    Button("如果有一天真的要分开") { showRelation = true }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(mood.stone.opacity(0.72))
                }
                Button("注销账号") {
                    confirm = hasPartner ? "delete-blocked" : "delete"
                }
                .frame(maxWidth: .infinity)
                .foregroundStyle(mood.stone)
                }
                .padding(.bottom, 12)
            }
            .padding(20)
            .frame(minHeight: proxy.size.height, alignment: .top)
            .loverReadableWidth()
        }
        }
        .background(mood.background.ignoresSafeArea())
        .overlay { LoverNoticeBanner() }
        .fullScreenCover(isPresented: $showChangePhone) {
            ChangePhonePage(currentPhone: phone)
        }
        .fullScreenCover(isPresented: $showRelation) {
            LeaveRelationshipPage(reason: $reason) { note in
                await leave(note)
            }
        }
        .alert(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            if confirm == "cancel" {
                Button("先留着", role: .cancel) { confirm = nil }
                Button("收回申请") {
                    let action = confirm
                    Task { await applyConfirm(action) }
                }
            } else if confirm == "confirm" {
                Button("我们继续") { Task { await keepTogether() } }
                Button("答应分开", role: .destructive) {
                    let action = confirm
                    Task { await applyConfirm(action) }
                }
            } else if confirm == "delete" {
                Button("取消", role: .cancel) { confirm = nil }
                Button("注销", role: .destructive) {
                    let action = confirm
                    Task { await applyConfirm(action) }
                }
            } else if confirm == "delete-blocked" {
                Button("知道了", role: .cancel) { confirm = nil }
            } else {
                Button("取消", role: .cancel) { confirm = nil }
                Button("确认") {
                    let action = confirm
                    Task { await applyConfirm(action) }
                }
            }
        } message: {
            Text(confirmMessage)
        }
    }

    private var confirmTitle: String {
        switch confirm {
        case "confirm": return "确定要答应分开吗"
        case "cancel": return "收回分开的申请？"
        case "delete", "delete-blocked": return "注销账号？"
        default: return "确认退出？"
        }
    }

    private var confirmMessage: String {
        switch confirm {
        case "confirm": return "点头之后就不能撤回。这些日子会留下，但你们都无法再查看。如果还想走下去，就选择继续。"
        case "cancel": return "收回之后，对方就不会再被问到。你们还是现在这样。"
        case "delete-blocked": return "还在一段关系里。请先解除关系，再注销账号。"
        case "delete": return "注销后，这个账号和个人时光、信件都会被删除，无法恢复。"
        default: return "退出后可再次使用手机号登录。"
        }
    }

    private func settingLine(_ system: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: system).font(.system(size: 20)).foregroundStyle(mood.soft)
                .frame(width: 40, height: 40).background(mood.blush, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold).foregroundStyle(mood.ink)
                Text(detail).font(.footnote).foregroundStyle(mood.stone)
            }
            Spacer(minLength: 24)
        }
        .padding(14)
        .overlay(alignment: .trailing) {
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(mood.stone.opacity(0.7)).padding(.trailing, 14)
        }
        .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(mood.softOutline.opacity(0.65)))
    }

    /// action 必须在按钮闭包里同步捕获：alert 收起会先把 confirm 置 nil，Task 里再读就丢了。
    private func applyConfirm(_ action: String?) async {
        confirm = nil
        do {
            switch action {
            case "logout":
                await repository.logout()
            case "delete":
                try await repository.deleteAccount()
            case "cancel":
                if let id = repository.session.pendingUnbinding?.id {
                    try await repository.cancelUnbinding(id: id)
                }
            case "confirm":
                if let id = repository.session.pendingUnbinding?.id {
                    try await repository.confirmUnbinding(id: id)
                }
            default:
                break
            }
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
        }
    }

    private func keepTogether() async {
        confirm = nil
        guard let id = repository.session.pendingUnbinding?.id else { return }
        do { try await repository.cancelUnbinding(id: id) }
        catch { notices.error((error as? BackendError)?.message ?? "操作失败") }
    }

    private func leave(_ note: String) async -> Bool {
        do {
            try await repository.requestUnbinding(reason: note.nilIfEmpty)
            return true
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
            return false
        }
    }
}

private struct ChangePhonePage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    let currentPhone: String
    @State private var step = 0
    @State private var proof = ""
    @State private var currentCode = ""
    @State private var phone = ""
    @State private var code = ""
    @State private var currentCooldown = 0
    @State private var nextCooldown = 0
    @State private var busy = false

    var body: some View {
        GeometryReader { proxy in
        ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button {
                    if step == 1 { step = 0 } else { dismiss() }
                } label: {
                    Image(systemName: "chevron.left").foregroundStyle(mood.accent)
                        .frame(width: 48, height: 48)
                }
                Text("修改手机号").font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(mood.accent)
                Spacer()
            }
            if step == 0 {
                Text("先验证当前手机号。验证码会发到这个号码上。")
                    .foregroundStyle(mood.stone)
                Text(currentPhone.isEmpty ? "未记录" : currentPhone)
                    .font(.title2)
                if proof.isEmpty {
                    HStack(alignment: .bottom, spacing: 10) {
                        SoftField(label: "验证码", text: $currentCode, keyboard: .numberPad, limit: 6)
                        Button(currentCooldown > 0 ? "\(currentCooldown)s" : "获取") {
                            Task { await sendCurrentCode() }
                        }
                        .buttonStyle(LoverTonalButtonStyle())
                        .disabled(currentCooldown > 0 || busy)
                    }
                    Button("下一步") { Task { await verifyCurrent() } }
                        .buttonStyle(LoverPrimaryButtonStyle())
                        .disabled(currentCode.count != 6 || busy)
                } else {
                    Text("当前手机号已验证").foregroundStyle(mood.stone)
                    Button("下一步") { step = 1 }
                        .buttonStyle(LoverPrimaryButtonStyle())
                    Button("重新验证") { proof = "" }
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(mood.stone)
                }
                Spacer()
                Text("如果这个号码已经收不到短信，请发邮件至 zhouzhuheyuan@zzhysmart.cn")
                    .font(.footnote)
                    .foregroundStyle(mood.stone.opacity(0.72))
            } else {
                Text("再验证新手机号。更换后，用新号码登录。")
                    .foregroundStyle(mood.stone)
                SoftField(label: "新手机号", text: $phone, placeholder: "请输入新手机号", keyboard: .phonePad, limit: 11)
                HStack(alignment: .bottom, spacing: 10) {
                    SoftField(label: "验证码", text: $code, keyboard: .numberPad, limit: 6)
                    Button(nextCooldown > 0 ? "\(nextCooldown)s" : "获取") {
                        Task { await sendNewCode() }
                    }
                    .buttonStyle(LoverTonalButtonStyle())
                    .disabled(phone.count != 11 || nextCooldown > 0 || busy)
                }
                Button(busy ? "更换中…" : "确认更换") { Task { await submit() } }
                    .buttonStyle(LoverPrimaryButtonStyle())
                    .disabled(phone.count != 11 || code.count != 6 || busy)
                Spacer()
            }
        }
        .padding(20)
        .frame(minHeight: proxy.size.height, alignment: .top)
        .loverReadableWidth()
        }
        }
        .background(mood.background.ignoresSafeArea())
        .overlay { LoverNoticeBanner() }
        .onChange(of: phone) { _, value in
            let digits = value.filter(\.isNumber)
            if digits != value { phone = String(digits.prefix(11)) }
        }
        .onChange(of: code) { _, value in
            let digits = value.filter(\.isNumber)
            if digits != value { code = String(digits.prefix(6)) }
        }
        .onChange(of: currentCode) { _, value in
            let digits = value.filter(\.isNumber)
            if digits != value { currentCode = String(digits.prefix(6)) }
        }
    }

    private func sendCurrentCode() async {
        busy = true
        do {
            let response = try await repository.sendCurrentPhoneCode()
            busy = false
            notices.success("验证码已发送")
            await countDown(response.cooldownSeconds ?? 0) { currentCooldown = $0 }
        } catch {
            busy = false
            notices.error((error as? BackendError)?.message ?? "发送失败")
        }
    }

    private func verifyCurrent() async {
        busy = true
        defer { busy = false }
        do {
            proof = try await repository.verifyCurrentPhone(code: currentCode)
            currentCode = ""
            step = 1
        } catch {
            notices.error((error as? BackendError)?.message ?? "验证失败")
        }
    }

    private func sendNewCode() async {
        busy = true
        do {
            let response = try await repository.sendPhoneCode(phone: phone, proof: proof)
            busy = false
            notices.success("验证码已发送")
            await countDown(response.cooldownSeconds ?? 0) { nextCooldown = $0 }
        } catch {
            busy = false
            notePhoneError(error, fallback: "发送失败")
        }
    }

    private func submit() async {
        busy = true
        defer { busy = false }
        do {
            try await repository.changePhone(phone: phone, code: code, proof: proof)
            notices.success("手机号已更换")
            dismiss()
        } catch {
            notePhoneError(error, fallback: "更换失败")
        }
    }

    private func notePhoneError(_ error: Error, fallback: String) {
        let message = (error as? BackendError)?.message ?? fallback
        if message.contains("请先验证当前手机号") {
            proof = ""
            step = 0
        }
        notices.error(message)
    }

    private func countDown(_ seconds: Int, assign: (Int) -> Void) async {
        var left = seconds > 0 ? seconds : 60
        assign(left)
        while left > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            left -= 1
            assign(left)
        }
    }
}

private struct LeaveRelationshipPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Binding var reason: String
    var onSend: (String) async -> Bool
    @State private var ask = false
    @State private var busy = false

    var body: some View {
        GeometryReader { proxy in
        ScrollView {
        VStack(alignment: .leading, spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").frame(width: 48, height: 48)
            }
            .foregroundStyle(mood.stone)
            .disabled(busy)
            .accessibilityLabel("返回")
            Text("先别急着分开")
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .foregroundStyle(mood.accent)
                .padding(.top, 12)
            Text("这里是你们两个人的地方。日子、照片和信，都是一天一天放进来的。")
            Text("分开要两个人都点头。在对方同意之前，一切还和现在一样，也可以把申请收回。")
            Text("一旦分开，时光、信件和纪念日都还留着，但你们谁也打不开了。")
            SoftField(label: "想对对方说的话（可以不写）", text: $reason, limit: RelationshipMessage.limit, minLines: 3)
                .disabled(busy)
            Spacer()
            Button(busy ? "发送中…" : "我还是想申请分开") { ask = true }
                .disabled(busy)
                .font(.footnote)
                .foregroundStyle(mood.stone)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
        }
        .padding(24)
        .frame(minHeight: proxy.size.height, alignment: .topLeading)
        .loverReadableWidth()
        }
        }
        .background(mood.background.ignoresSafeArea())
        .overlay { LoverNoticeBanner() }
        .alert("再留一留，好吗", isPresented: $ask) {
            Button("再留一留", role: .cancel) {}
            Button("送出申请") {
                guard !busy else { return }
                busy = true
                Task {
                    let sent = await onSend(RelationshipMessage.clamped(reason))
                    busy = false
                    if sent { dismiss() }
                }
            }
        } message: {
            Text("申请送出后，对方会看到。对方拒绝的话，这段关系就继续。对方同意之后，时光、信件和纪念日都还留着，但你们谁也打不开了。")
        }
    }
}

private struct PhoneBindSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @State private var phone = ""
    @State private var lookup: UserLookupResponse?
    @State private var lookingUp = false
    @State private var lookupFailed = false
    @State private var sending = false

    var body: some View {
        NavigationStack {
            ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("绑定另一半")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                Text("输入对方已注册的手机号，等待对方同意后完成绑定")
                    .foregroundStyle(mood.stone)
                SoftField(
                    label: "对方手机号",
                    text: $phone,
                    placeholder: "11 位手机号",
                    keyboard: .phonePad,
                    limit: 11
                )
                lookupStatus
                Button(sending ? "发送中…" : "发送绑定请求") {
                    Task { await submit() }
                }
                .buttonStyle(LoverPrimaryButtonStyle())
                .disabled(!canSend)
            }
            .padding(24)
            .loverSheetContentHeight()
            }
            .background(mood.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: phone) { _, value in
                let digits = String(value.filter(\.isNumber).prefix(11))
                if digits != value { phone = digits }
            }
            .task(id: phone) {
                lookup = nil
                lookupFailed = false
                guard phone.count == 11 else {
                    lookingUp = false
                    return
                }
                lookingUp = true
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    try Task.checkCancellation()
                    let result = try await repository.lookupUser(phone: phone)
                    try Task.checkCancellation()
                    lookup = result
                } catch is CancellationError {
                    return
                } catch {
                    lookupFailed = true
                }
                lookingUp = false
            }
            .overlay { LoverNoticeBanner() }
        }
        .loverAdaptiveSheet()
        .interactiveDismissDisabled(sending)
    }

    @ViewBuilder
    private var lookupStatus: some View {
        if phone.count == 11 {
            if lookingUp {
                Text("正在查找账号…").font(.footnote).foregroundStyle(mood.stone)
            } else if lookupFailed {
                Text("查找失败，请稍后重试").font(.footnote).foregroundStyle(mood.stone)
            } else if lookup?.found == false {
                Text("没有对应账号").foregroundStyle(mood.error)
            } else if lookup?.selfUser == true {
                Text("不能绑定自己的手机号").foregroundStyle(mood.error)
            } else if let lookup, lookup.found {
                HStack(spacing: 12) {
                    PersonAvatar(nickname: lookup.nickname?.nilIfEmpty ?? "对方", avatarUrl: lookup.avatarUrl)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lookup.nickname?.nilIfEmpty ?? "Lover 用户")
                            .fontWeight(.semibold)
                            .foregroundStyle(mood.accent)
                        Text("已找到对方账号").font(.footnote).foregroundStyle(mood.stone)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }

    private var canSend: Bool {
        phone.count == 11 && lookup?.found == true && lookup?.selfUser != true && !lookingUp && !sending
    }

    private func submit() async {
        guard canSend else { return }
        sending = true
        defer { sending = false }
        do {
            try await repository.requestBind(phone: phone)
            notices.success("已发送绑定请求")
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
        }
    }
}

struct MediaDetailSheet: View {
    @State var item: MediaItem

    var body: some View {
        MemoryDetailView(item: item)
    }
}

private struct SameDayPromptModel: Equatable {
    var id: String
    var caption: String
    var count: Int
}

private struct SameDayLovePrompt: View {
    let prompt: SameDayPromptModel
    let onBrowse: () -> Void
    let onCreate: () -> Void
    let onStay: () -> Void
    @Environment(\.mood) private var mood

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onStay)
            VStack(alignment: .leading, spacing: 12) {
                Text("这一天，已经有 TA 的时光")
                    .font(mood.solo ? LoverFont.garamond(22) : .system(size: 22, weight: .regular, design: .serif))
                    .foregroundStyle(mood.accent)
                Text(sameDayMessage(prompt))
                    .font(.system(size: 14))
                    .foregroundStyle(mood.stone)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onBrowse) {
                    Text("去 TA 的时光里")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(mood.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                Button(action: onCreate) {
                    Text("仍然新建一条")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(mood.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(mood.blush, in: Capsule())
                }
                .buttonStyle(.plain)
                Button(action: onStay) {
                    Text("先留在这里")
                        .font(.system(size: 14))
                        .foregroundStyle(mood.stone)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(22)
            .frame(maxWidth: 360)
            .background(mood.background, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 28)
        }
    }
}

private func sameDayMessage(_ prompt: SameDayPromptModel) -> String {
    let lead = prompt.count > 1
        ? "这一天，TA 一共轻轻留下了 \(prompt.count) 段时光。先带你去最近的一段。"
        : "这一天，TA 已经轻轻留下了一段时光。"
    let raw = prompt.caption.trimmingCharacters(in: .whitespacesAndNewlines)
    let quote: String
    if raw.isEmpty {
        quote = ""
    } else {
        let shown = raw.count <= 36 ? raw : String(raw.prefix(36)) + "…"
        quote = "\n「\(shown)」"
    }
    return lead + quote + "\n可以直接走进那一段，把你的照片和想说的话补进去。也可以另起一条，把这一天再写一遍。"
}

struct MediaComposeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var existing: MediaItem?
    var onDeleted: () -> Void = {}
    var onOpenPartner: (String) -> Void = { _ in }
    @State private var caption = ""
    @State private var date = Date()
    @State private var cells: [MediaDraftCell] = []
    @State private var seeded = false
    @State private var busy = false
    @State private var confirmDelete = false
    @State private var confirmAbandon = false
    @State private var sameDayPrompt: SameDayPromptModel?
    @State private var draftDropped = false
    @State private var draftEditor = UUID()
    @State private var draftUserId = ""
    @State private var draftOwner: UUID?
    @State private var draftLoadFailed = false
    @State private var draftAttempt = 0
    @State private var autosave: Task<Void, Never>?
    @State private var importing = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var duplicateIDs: Set<String> = []
    @State private var duplicateFlashToken = 0
    @State private var resumedDraft = false
    @State private var problemIndex: Int? = nil
    @State private var formError: String? = nil
    /// 对齐安卓 MediaEditScreen dirty 判定：记录初始媒体顺序。
    @State private var initialKeys: [String] = []
    @State private var datePrefill = MediaDatePrefill()

    private var isOwner: Bool {
        guard let existing else { return true }
        return existing.uploaderId == repository.session.user?.id
    }

    /// 照片和日期双方都能改。删除整条只有创建者可以；未完成的去哪玩草稿双方都能删。
    private var canEditMedia: Bool { true }

    private var canDelete: Bool {
        isOwner || existing?.origin == "outing"
    }

    private var pageTitle: String {
        if existing != nil { return "编辑时光" }
        return mood.solo ? "存下这一刻的时光" : "存下这些属于我们的时光"
    }

    private var pageSubtitle: String {
        if existing != nil {
            return canEditMedia ? "可修改描述与媒体 · 长按拖动排序" : "仅可修改文字描述"
        }
        if resumedDraft && (!caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !cells.isEmpty) {
            return "继续上次未完成的时光"
        }
        return cells.isEmpty ? "添加照片或视频" : "已选 \(cells.count) 项 · 点击预览 · 长按排序"
    }

    private var dirty: Bool {
        guard let existing else { return true }
        if caption.trimmingCharacters(in: .whitespacesAndNewlines)
            != existing.caption.trimmingCharacters(in: .whitespacesAndNewlines) { return true }
        if canEditMedia && dayString(date) != existing.mediaDate { return true }
        return cells.map(\.id) != initialKeys
    }

    private var actionEnabled: Bool {
        seeded && !busy && !importing && !cells.isEmpty && (existing == nil || dirty)
    }

    var body: some View {
        LoverComposerPage(
            title: pageTitle,
            subtitle: importing ? "正在读取照片或视频…" : pageSubtitle,
            actionEnabled: actionEnabled,
            actionLabel: existing == nil
                ? (busy ? "上传中…" : "存下这段时光")
                : (busy ? "处理中…" : "保存"),
            showTopAction: false,
            secondaryLabel: existing == nil ? "放弃" : nil,
            onSecondary: existing == nil ? { confirmAbandon = true } : nil,
            secondaryEnabled: !busy,
            onClose: { closeComposer() },
            onAction: { Task { await save() } }
        ) {
            if existing == nil {
                if cells.isEmpty {
                    MediaPickEmptyCard(cells: $cells, pickerItems: $pickerItems)
                        .disabled(importing)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        MediaDraftGrid(
                            cells: $cells,
                            keepAtLeastOne: false,
                            problemIndex: problemIndex,
                            duplicateIDs: duplicateIDs,
                            duplicateFlashToken: duplicateFlashToken
                        )
                    if let formError {
                        Text(formError)
                            .font(.system(size: 13))
                            .foregroundStyle(Color(red: 0.89, green: 0.36, blue: 0.36))
                    }
                        Text("长按拖动可调整顺序")
                            .font(.system(size: 13))
                            .foregroundStyle(mood.stone)
                    }
                    MediaAddButton(cells: $cells, pickerItems: $pickerItems)
                        .disabled(importing)
                }
                SoftField(label: "这一刻想说…", text: $caption, placeholder: "写给这段时光的一句话", limit: 200, minLines: 3)
                LoverDateField(
                    label: "记录日期",
                    selection: Binding(get: { date }, set: {
                        datePrefill.manuallyEdited = true
                        date = $0
                    }),
                    maxDate: Date(),
                    supportingText: "优先使用第一张照片的拍摄日期，可手动修改"
                )
            } else {
                if cells.isEmpty {
                    Text("至少需要保留一张照片或视频")
                        .font(.system(size: 16))
                        .foregroundStyle(mood.error)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        MediaDraftGrid(
                            cells: $cells,
                            canEdit: canEditMedia,
                            duplicateIDs: duplicateIDs,
                            duplicateFlashToken: duplicateFlashToken
                        )
                        if canEditMedia && cells.count > 1 {
                            Text("长按拖动可调整顺序")
                                .font(.system(size: 13))
                                .foregroundStyle(mood.stone)
                        }
                    }
                }
                if canEditMedia {
                    MediaAddButton(cells: $cells, pickerItems: $pickerItems)
                        .disabled(importing)
                }
                SoftField(label: "这一刻想说…", text: $caption, placeholder: "写给这段时光的一句话", limit: 200, minLines: 3)
                if canEditMedia {
                    LoverDateField(
                        label: "记录日期",
                        selection: $date,
                        maxDate: Date(),
                        supportingText: "双方都可以修改记录日期"
                    )
                } else {
                    HStack {
                        Text("记录日期")
                            .font(.system(size: 16))
                            .foregroundStyle(mood.stone)
                        Spacer()
                        Text(existing?.mediaDate ?? "")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(mood.accent)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 16)
                    .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                if canDelete {
                    LoverDangerOutlineButton(
                        label: "删除这段时光",
                        systemImage: nil,
                        tint: mood.error,
                        borderOpacity: 1,
                        borderTint: mood.softOutline
                    ) { confirmDelete = true }
                }
            }
        }
        .disabled(busy || !seeded)
        .interactiveDismissDisabled(busy)
        .overlay {
            if !seeded {
                ZStack {
                    mood.background.ignoresSafeArea()
                    if draftLoadFailed {
                        VStack(spacing: 16) {
                            Text("草稿读取失败，已保留原文件")
                            Button("重新加载") { draftAttempt += 1 }
                            Button("返回") { dismiss() }
                            Button("放弃草稿", role: .destructive) { confirmAbandon = true }
                        }
                    } else {
                        ProgressView()
                    }
                }
            }
        }
        .task(id: draftAttempt) {
            await ensurePhotoLibraryAccess()
            guard !seeded else { return }
            draftLoadFailed = false
            if let existing {
                caption = existing.caption
                if let parsed = dateFromDay(existing.mediaDate) { date = parsed }
                cells = existing.assets.sorted { $0.sortOrder < $1.sortOrder }.map { .remote($0) }
            } else {
                draftUserId = repository.session.user?.id ?? "local"
                draftOwner = repository.session.generation
                do {
                    let draft = try await TimelineDraftStore.shared.load(userId: draftUserId, editor: draftEditor)
                    guard !Task.isCancelled, draftOwner == repository.session.generation else { return }
                    if let draft {
                        caption = draft.caption
                        date = draft.date
                        cells = draft.picks.map { .local($0) }
                        datePrefill.manuallyEdited = true
                        resumedDraft = true
                    }
                } catch {
                    if !Task.isCancelled { draftLoadFailed = true }
                    return
                }
            }
            initialKeys = cells.map(\.id)
            seeded = true
        }
        .onChange(of: cells.map(\.id)) { _, _ in
            guard existing == nil, !importing else { return }
            scheduleDraft()
            prefillDateFromFirstPick()
        }
        .onChange(of: importing) { _, active in
            guard existing == nil, !active else { return }
            scheduleDraft()
            prefillDateFromFirstPick()
        }
        .onChange(of: caption) { _, _ in scheduleDraft(debounce: true) }
        .onChange(of: date) { _, _ in scheduleDraft() }
        .onChange(of: pickerItems) { _, items in
            startPickedMediaImport(
                items,
                cells: $cells,
                reset: $pickerItems,
                importing: $importing,
                deduplicate: true,
                notices: notices,
                onDuplicates: { ids in
                    duplicateIDs = ids
                    duplicateFlashToken += 1
                }
            )
        }
        .onDisappear { scheduleDraft() }
        .alert("放弃这次创建？", isPresented: $confirmAbandon) {
            Button("继续编辑", role: .cancel) {}
            Button("放弃", role: .destructive) { abandonDraft() }
        } message: {
            Text("已选的照片、视频和文字会从这台手机上删除。")
        }
        .alert("删除这段时光？", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { Task { await deleteExisting() } }
        } message: {
            Text("将删除整条时光及其中的全部照片/视频，确认删除吗？")
        }
        .overlay {
            if let prompt = sameDayPrompt {
                SameDayLovePrompt(
                    prompt: prompt,
                    onBrowse: {
                        let id = prompt.id
                        sameDayPrompt = nil
                        onOpenPartner(id)
                        dismiss()
                    },
                    onCreate: {
                        sameDayPrompt = nil
                        Task { await save(forceNew: true) }
                    },
                    onStay: { sameDayPrompt = nil }
                )
            }
        }
    }

    private var draftSnapshot: TimelineDraftStore.Snapshot {
        let picks = cells.compactMap { cell -> PickedMedia? in
            if case .local(let pick) = cell { return pick }
            return nil
        }
        return .init(caption: caption, date: date, picks: picks)
    }

    private func prefillDateFromFirstPick() {
        guard case .local(let first) = cells.first, first.ready else { return }
        if let suggested = datePrefill.consume(takenAt: first.takenAt) { date = suggested }
    }

    private func scheduleDraft(debounce: Bool = false) {
        guard existing == nil, !draftDropped, seeded, !busy, !importing else { return }
        guard !cells.contains(where: { cell in
            if case .local(let pick) = cell { return !pick.ready }
            return false
        }) else { return }
        autosave?.cancel()
        let snapshot = draftSnapshot
        let user = draftUserId
        let editor = draftEditor
        autosave = Task {
            do {
                if debounce { try await Task.sleep(for: .milliseconds(300)) }
                try await TimelineDraftStore.shared.save(userId: user, editor: editor, snapshot: snapshot)
            } catch is CancellationError { return }
            catch { notices.error("草稿未能保存，请检查存储空间") }
        }
    }

    private func closeComposer() {
        guard !busy else { return }
        guard existing == nil else { dismiss(); return }
        finishDraft(publish: false)
    }

    private func finishDraft(publish: Bool) {
        guard !busy, !draftDropped, draftOwner == repository.session.generation else { return }
        busy = true
        autosave?.cancel()
        let snapshot = draftSnapshot
        let jobId = publish ? UUID() : nil
        Task {
            defer { busy = false }
            do {
                try await TimelineDraftStore.shared.save(userId: draftUserId, editor: draftEditor,
                                                        snapshot: snapshot, jobId: jobId)
                draftDropped = true
                guard draftOwner == repository.session.generation else {
                    if let jobId { await TimelineDraftStore.shared.markIdle([jobId]) }
                    return
                }
                if let jobId {
                    repository.enqueueMedia(id: jobId, picks: snapshot.picks, caption: snapshot.caption,
                                            date: dayString(snapshot.date))
                }
                dismiss()
            } catch {
                notices.error("草稿未能保存，请检查存储空间后重试")
            }
        }
    }

    private func oversizeNotice(_ messages: [String]) -> String {
        let images = messages.contains { $0.contains("图片") && $0.contains("不能超过") }
        let videos = messages.contains { $0.contains("视频") && $0.contains("不能超过") }
        if images && videos {
            return "有照片或视频尺寸过大。照片请上传 30MB 以下，视频请上传 200MB 以下"
        }
        if videos {
            return "有视频尺寸过大，请上传 200MB 以下的视频"
        }
        if images {
            return "有照片尺寸过大，请上传 30MB 以下的图片"
        }
        return messages.first ?? "上传失败"
    }

    private func abandonDraft() {
        guard !busy else { return }
        busy = true
        autosave?.cancel()
        Task {
            defer { busy = false }
            do {
                try await TimelineDraftStore.shared.discard(userId: draftUserId, editor: draftEditor)
                draftDropped = true
                dismiss()
            } catch { notices.error("未能删除草稿，请重试") }
        }
    }

    private func save(forceNew: Bool = false) async {
        guard actionEnabled else { return }
        guard existing?.hasCompleteAssetList != false else {
            notices.error("媒体信息不完整，请重新加载")
            return
        }
        if existing == nil {
            let picks = cells.compactMap { cell -> PickedMedia? in
                if case .local(let pick) = cell { return pick }
                return nil
            }
            let hits = picks.enumerated().compactMap { pair -> (Int, String)? in
                guard let message = TimelineDraftStore.sizeProblem(pair.element) else { return nil }
                return (pair.offset, message)
            }
            if let first = hits.first {
                problemIndex = first.0
                let summary = oversizeNotice(hits.map(\.1))
                formError = summary
                notices.error(summary)
                return
            }
            formError = nil
            problemIndex = nil
            if !forceNew && repository.session.linked {
                busy = true
                let same = await repository.partnerMediaOnDate(dayString(date))
                busy = false
                if let first = same.first(where: { !$0.id.isEmpty }) {
                    sameDayPrompt = SameDayPromptModel(id: first.id, caption: first.caption, count: same.count)
                    return
                }
            }
            finishDraft(publish: true)
            return
        }
        if let existing {
            if cells.contains(where: { cell in
                if case .local(let pick) = cell { return !pick.ready }
                return false
            }) {
                notices.error("照片或视频还在读取，请稍候")
                return
            }
            if let pending = repository.pendingMediaEdit {
                notices.error(pending.failed ? "请先重试保存" : "这段时光正在保存")
                return
            }
            let savedDate = canEditMedia ? dayString(date) : existing.mediaDate
            let preview = repository.mediaEditPreview(
                existing: existing,
                caption: caption,
                date: savedDate,
                cells: cells
            )
            repository.startMediaEdit(
                preview: preview,
                caption: caption,
                date: savedDate,
                cells: cells,
                canEditAssets: canEditMedia
            )
            dismiss()
        }
    }

    private func deleteExisting() async {
        guard let id = existing?.id, canDelete, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await repository.deleteMedia(id: id)
            onDeleted()
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "删除失败")
        }
    }
}

struct MemoryComposeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var memory: PendingOutingMemory
    @Environment(\.mood) private var mood
    @State private var caption = ""
    @State private var cells: [MediaDraftCell] = []
    @State private var busy = false
    @State private var offer: OutingCompleteResult?
    @State private var date = Date()
    @State private var confirmDeleteDraft = false
    @State private var importing = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var duplicateIDs: Set<String> = []
    @State private var duplicateFlashToken = 0
    @State private var seeded = false
    @State private var loadFailed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let offer, !offer.favorited {
                favoriteOffer(offer)
            } else if !seeded {
                VStack(spacing: 16) {
                    if loadFailed {
                        Text("草稿加载失败，暂时无法编辑")
                        Button("重新加载") { attempt += 1 }
                    } else {
                        ProgressView("正在加载草稿")
                    }
                    Button("返回") { dismiss() }
                }
            } else {
                LoverComposerPage(
                    title: "补记这次时光",
                    subtitle: importing ? "正在读取照片或视频…" : (cells.isEmpty ? "添加照片或视频" : "已选 \(cells.count) 项 · 点击预览 · 长按排序"),
                    actionEnabled: !busy && !importing && !cells.isEmpty,
                    actionLabel: "完成这次时光",
                    showTopAction: false,
                    onClose: { dismiss() },
                    onAction: { Task { await save() } }
                ) {
                    MemoryPlaceHeader(memory: memory)
                    if cells.isEmpty {
                        MediaPickEmptyCard(cells: $cells, pickerItems: $pickerItems)
                            .disabled(importing)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            MediaDraftGrid(
                                cells: $cells,
                                duplicateIDs: duplicateIDs,
                                duplicateFlashToken: duplicateFlashToken
                            )
                            if cells.count > 1 {
                                Text("长按拖动可调整顺序")
                                    .font(.system(size: 13))
                                    .foregroundStyle(mood.stone)
                            }
                        }
                        MediaAddButton(cells: $cells, pickerItems: $pickerItems)
                            .disabled(importing)
                    }
                    SoftField(label: "这一次想说…", text: $caption, placeholder: "想补一句就写在这里", limit: 200, minLines: 3)
                    LoverDateField(
                        label: "记录日期",
                        selection: $date,
                        maxDate: Date(),
                        supportingText: "优先使用草稿日期，可手动修改"
                    )
                    LoverDangerOutlineButton(label: "删除这次时光记录") { confirmDeleteDraft = true }
                        .disabled(busy)
                }
                .disabled(busy)
            }
        }
        .interactiveDismissDisabled(busy)
        .onChange(of: pickerItems) { _, items in
            startPickedMediaImport(
                items,
                cells: $cells,
                reset: $pickerItems,
                importing: $importing,
                deduplicate: true,
                notices: notices,
                onDuplicates: { ids in
                    duplicateIDs = ids
                    duplicateFlashToken += 1
                }
            )
        }
        .task(id: attempt) {
            await ensurePhotoLibraryAccess()
            guard !seeded else { return }
            loadFailed = false
            caption = memory.caption
            if let parsed = dateFromDay(memory.mediaDate) { date = parsed }
            // assetOrder 是全量替换，旧草稿未读完时不能开放编辑。
            if !memory.mediaItemId.isEmpty {
                do {
                    let item = try await repository.outingMemoryMedia(id: memory.mediaItemId)
                    guard !Task.isCancelled else { return }
                    cells = item.assets.sorted { $0.sortOrder < $1.sortOrder }.map { .remote($0) }
                    if caption.isEmpty { caption = item.caption }
                    if let parsed = dateFromDay(item.mediaDate) { date = parsed }
                } catch {
                    if !Task.isCancelled { loadFailed = true }
                    return
                }
            }
            seeded = true
        }
        .alert("删除这次时光记录？", isPresented: $confirmDeleteDraft) {
            Button("再想想", role: .cancel) {}
            Button("删除", role: .destructive) { Task { await deleteDraft() } }
        } message: {
            Text("只会删除这条时光草稿，邀约本身会保留，之后可以重新补记。")
        }
    }

    /// 对齐安卓 `FavoriteOffer`：整页 background 居中，无导航栏，圆角 28 主按钮 + 「先不收藏」。
    private func favoriteOffer(_ offer: OutingCompleteResult) -> some View {
        VStack(spacing: 0) {
            Text("这次去过了")
                .font(.system(size: 10, weight: .medium))
                .tracking(1.2)
                .foregroundStyle(mood.soft)
            Text(offer.placeName.isEmpty ? memory.placeName : offer.placeName)
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .foregroundStyle(mood.accent)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            if !offer.area.isEmpty {
                Text(offer.area)
                    .font(.system(size: 14))
                    .foregroundStyle(mood.stone)
                    .padding(.top, 6)
            }
            Text("要收进我们喜欢的地址吗？之后两个人都可以从这座城市的喜欢里挑选。")
                .font(.system(size: 14))
                .foregroundStyle(mood.stone)
                .multilineTextAlignment(.center)
                .padding(.top, 18)
                .padding(.bottom, 28)
            Button {
                Task { await keep(offer.placeId) }
            } label: {
                Text("收藏我们喜欢的地址")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(mood.soft, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(busy || offer.placeId.isEmpty)
            Button("先不收藏") { dismiss() }
                .font(.system(size: 15))
                .foregroundStyle(mood.stone)
                .disabled(busy)
                .padding(.top, 8)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(mood.background.ignoresSafeArea())
    }

    private func keep(_ placeId: String) async {
        busy = true
        defer { busy = false }
        do {
            try await repository.favoriteOutingPlace(placeId: placeId)
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "收藏失败")
        }
    }

    private func save() async {
        guard seeded, !busy, !importing else { return }
        guard !cells.isEmpty else {
            notices.error("请至少保留一项照片或视频")
            return
        }
        busy = true
        defer { busy = false }
        do {
            // 以 cells 当前顺序全量同步媒体（已有 remote + 新选 local 交叉混排），对齐安卓 saveAndComplete。
            var mediaId = memory.mediaItemId
            if mediaId.isEmpty, !memory.id.isEmpty {
                mediaId = try await repository.makeupOutingMemory(id: memory.id).mediaItemId
            }
            if !mediaId.isEmpty {
                try await repository.saveMedia(
                    id: mediaId,
                    caption: caption,
                    date: dayString(date),
                    cells: cells,
                    canEditAssets: true
                )
            }
            if !memory.id.isEmpty {
                let done = try await repository.completeOuting(id: memory.id)
                if done.favorited || done.placeId.isEmpty {
                    dismiss()
                } else {
                    offer = done
                }
            } else {
                dismiss()
            }
        } catch {
            notices.error((error as? BackendError)?.message ?? "保存失败")
        }
    }

    /// 只删时光草稿（media_item），邀约保留；外键 on delete set null 自动清 mediaItemId（对齐安卓 confirmDeleteDraft）。
    private func deleteDraft() async {
        guard !memory.mediaItemId.isEmpty, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await repository.deleteMedia(id: memory.mediaItemId)
            await repository.refreshOutingState()
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "删除失败")
        }
    }
}

/// 补记页顶部「去哪玩 · 待完成邀约」地点信息卡——对齐安卓 OutingMemoryScreen 家族化头卡：
/// 地点照片背景 + 暖暗渐变 + 白字；无照片（或加载失败）回退 blush 底 + accent/soft/stone。
private struct MemoryPlaceHeader: View {
    @Environment(\.mood) private var mood
    let memory: PendingOutingMemory
    @State private var photo: UIImage?

    var body: some View {
        let url = memory.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasPhoto = !url.isEmpty
        let onPhoto = hasPhoto && photo != nil
        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(onPhoto ? Color.white.opacity(0.22) : Color.white.opacity(0.7))
                    .frame(width: 52, height: 52)
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 22))
                    .foregroundStyle(onPhoto ? Color.white : mood.soft)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("去哪玩 · 待完成邀约")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(onPhoto ? Color.white.opacity(0.78) : mood.soft)
                Text(memory.placeName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(onPhoto ? Color.white : mood.accent)
                    .lineLimit(1)
                if !memory.area.isEmpty {
                    Text(memory.area)
                        .font(.system(size: 13))
                        .foregroundStyle(onPhoto ? Color.white.opacity(0.7) : mood.stone)
                }
                if !memory.address.isEmpty {
                    Text(memory.address)
                        .font(.system(size: 11))
                        .foregroundStyle(onPhoto ? Color.white.opacity(0.7) : mood.stone)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                if hasPhoto, let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    hasPhoto ? Color.white : mood.blush.opacity(0.65)
                }
                if onPhoto {
                    LinearGradient(
                        colors: [Color.black.opacity(0.22), Color(hex: 0x4A2A32).opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .task(id: memory.imageUrl) {
            guard hasPhoto else { photo = nil; return }
            photo = await SignedImageCache.shared.load(urlString: memory.imageUrl, cacheKey: "outing-memory-\(memory.id)")
        }
    }
}

struct AnniversaryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var item: Anniversary?
    @State private var title = ""
    @State private var date = Date()
    @State private var yearly = true
    @State private var seeded = false
    @State private var confirmDelete = false
    @State private var busy = false

    var body: some View {
        LoverComposerPage(
            title: item == nil ? "新建纪念日" : "编辑纪念日",
            subtitle: item == nil
                ? (mood.solo ? "把重要的日子好好放进日历" : "把重要的日子好好放进我们的日历")
                : "修改这个重要的日子",
            actionEnabled: canSave,
            actionLabel: busy ? "保存中…" : "保存",
            onClose: { dismiss() },
            onAction: { Task { await save() } }
        ) {
            HStack(spacing: 14) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(mood.soft)
                    .frame(width: 52, height: 52)
                    .background(.white.opacity(0.7), in: Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("纪念类型").font(.system(size: 16, weight: .semibold)).foregroundStyle(mood.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(mood.blush.opacity(0.65), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            HStack(spacing: 10) {
                LoverEditorChip(label: "年度纪念", selected: yearly) { yearly = true }
                LoverEditorChip(label: "里程碑", selected: !yearly) { yearly = false }
            }
            SoftField(label: "纪念日名称", text: $title, placeholder: "例如：正式在一起", limit: 30)
            LoverDateField(label: "纪念日期", selection: $date)
            if item != nil {
                Spacer().frame(height: 12)
                LoverDangerOutlineButton(label: "删除此纪念日") { confirmDelete = true }
                    .disabled(busy)
            }
        }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .onAppear {
            guard !seeded else { return }
            seeded = true
            title = item?.title ?? ""
            yearly = item?.type != "milestone"
            if let raw = item?.date, let parsed = dateFromDay(raw) {
                date = parsed
            } else {
                date = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
            }
        }
        .alert("确认删除", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                Task { await remove() }
            }
        } message: {
            Text("删除后无法恢复，确定要删除「\(item?.title ?? "")」吗？")
        }
    }

    private var canSave: Bool {
        !busy && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() async {
        guard canSave else { return }
        busy = true
        defer { busy = false }
        let type = yearly ? "yearly" : "milestone"
        do {
            if let item {
                try await repository.updateAnniversary(id: item.id, title: title, date: dayString(date), type: type)
            } else {
                try await repository.addAnniversary(title: title, date: dayString(date), type: type)
            }
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "保存失败")
        }
    }

    private func remove() async {
        guard let id = item?.id, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await repository.deleteAnniversary(id: id)
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "删除失败")
        }
    }
}

struct LetterComposeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @State private var title = ""
    @State private var content = ""
    @State private var instant = true
    @State private var unlock = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    @State private var onBind = false
    @State private var sending = false
    @State private var seeded = false

    var body: some View {
        let linked = repository.session.linked
        LoverComposerPage(
            title: "写给 TA",
            subtitle: instant ? "即刻送达的一封情书" : "封存到未来的时间胶囊",
            actionEnabled: canSend,
            actionLabel: sending ? "发送中…" : (instant ? "寄出" : "封存"),
            onClose: { dismiss() },
            onAction: { Task { await save() } }
        ) {
            HStack(spacing: 10) {
                LoverEditorChip(label: "即时信", selected: instant) { if linked { instant = true } }
                LoverEditorChip(label: "时间胶囊", selected: !instant) { instant = false }
            }
            if !linked {
                Text("未绑定另一半时，只能写时间胶囊")
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
            }
            SoftField(label: "标题", text: $title, placeholder: "给这封信起个名字", limit: 40)
            SoftField(label: "想对 TA 说的话", text: $content, placeholder: "写下此刻的心意…", minLines: 10)
            if !instant {
                Button {
                    onBind.toggle()
                } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(onBind ? mood.soft : Color.clear)
                                .frame(width: 20, height: 20)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .stroke(onBind ? mood.soft : mood.stone.opacity(0.6), lineWidth: 1.5)
                                .frame(width: 20, height: 20)
                            if onBind {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        Text("在绑定另一半以后，自动开启")
                            .font(.system(size: 16))
                            .foregroundStyle(mood.stone)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if !onBind {
                    // 对齐安卓：解锁日期最早明天。
                    LoverDateField(
                        label: "解锁日期",
                        selection: $unlock,
                        minDate: Calendar.current.date(byAdding: .day, value: 1, to: Date()),
                        supportingText: "到期前双方都无法阅读正文"
                    )
                }
            }
        }
        .disabled(sending)
        .interactiveDismissDisabled(sending)
        .onAppear {
            guard !seeded else { return }
            seeded = true
            instant = linked
        }
    }

    private var canSend: Bool {
        !sending && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() async {
        guard canSend else { return }
        sending = true
        defer { sending = false }
        do {
            try await repository.addLetter(
                title: title,
                content: content,
                type: instant ? "instant" : "capsule",
                unlockDate: (!instant && !onBind) ? dayString(unlock) : nil,
                unlockOnBind: !instant && onBind
            )
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "寄出失败")
        }
    }
}

private struct LetterHistoryCard: View {
    @Environment(\.mood) private var mood
    var letter: Letter
    var viewerId: String?
    var onOpen: () -> Void

    private var unlocked: Bool { letter.isUnlocked }
    private var sealed: Bool { letter.isSealed(for: viewerId) }
    private var mine: Bool { viewerId != nil && letter.senderId == viewerId }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    letterBadge(
                        letter.type == "instant" ? "Instant" : "Time Capsule",
                        fill: letter.type == "instant" ? mood.blush : Color(hex: 0xE8E4DF),
                        ink: letter.type == "instant" ? mood.accent : mood.stone
                    )
                    if mine, let status = letter.deliveryStatus {
                        letterBadge(
                            status == "read" ? "已阅" : "已寄",
                            fill: status == "read" ? mood.soft.opacity(0.18) : mood.softOutline.opacity(0.35),
                            ink: status == "read" ? mood.soft : mood.stone
                        )
                    }
                    if sealed {
                        letterBadge("未拆", fill: Color(hex: 0xE53935).opacity(0.12), ink: Color(hex: 0xE53935))
                    }
                    Text(String(letter.createdAt.prefix(10)))
                        .font(.system(size: 11))
                        .foregroundStyle(mood.stone.opacity(0.6))
                        .lineLimit(1)
                }
                .padding(.trailing, 48)
                Text(letter.title)
                    .font(.system(size: 22, design: .serif))
                    .foregroundStyle(unlocked ? mood.accent.opacity(0.8) : mood.stone)
                    .padding(.top, 14)
                letterBody
                    .padding(.top, 8)
                Rectangle()
                    .fill(mood.softOutline.opacity(0.2))
                    .frame(height: 1)
                    .padding(.top, 16)
                HStack(spacing: 0) {
                    ZStack(alignment: .leading) {
                        Circle().fill(mood.blush).frame(width: 18, height: 18).overlay(Circle().stroke(.white, lineWidth: 1))
                        Circle().fill(mood.softSurface).frame(width: 18, height: 18).overlay(Circle().stroke(.white, lineWidth: 1)).offset(x: 12)
                    }
                    .frame(width: 30, height: 18, alignment: .leading)
                    Spacer(minLength: 8)
                    Text("FROM \(letter.senderNickname)")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(1.5)
                        .foregroundStyle(mood.stone.opacity(0.5))
                        .lineLimit(1)
                }
                .padding(.top, 10)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(unlocked && !sealed ? 0.06 : 0), radius: 2, y: 1)
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(mood.softOutline.opacity(0.4), lineWidth: 1)
            }
            .overlay(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(mood.soft.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: sealed ? "envelope.fill" : "heart.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(mood.soft.opacity(sealed ? 0.55 : 0.35))
                    }
                    .rotationEffect(.degrees(12))
                    .padding(24)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
    }

    @ViewBuilder
    private var letterBody: some View {
        if !unlocked {
            VStack(spacing: 6) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(mood.stone.opacity(0.4))
                Text(letterLockHint(letter))
                    .font(.system(size: 13).italic())
                    .foregroundStyle(mood.stone)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        } else if sealed {
            Text("轻触拆开这封信")
                .font(.system(size: 15).italic())
                .foregroundStyle(mood.soft)
        } else {
            Text((letter.summary?.nilIfEmpty ?? letter.content) ?? "")
                .font(.system(size: 15))
                .foregroundStyle(Color(hex: 0x78716C))
                .lineLimit(3)
        }
    }

    private var cardFill: Color {
        if sealed { return mood.blush.opacity(0.35) }
        if unlocked { return Color.white.opacity(0.96) }
        return Color(hex: 0xFAF8F5)
    }

    private func letterBadge(_ title: String, fill: Color, ink: Color) -> some View {
        Text(title)
            .font(.system(size: 8, weight: .medium))
            .tracking(0.8)
            .foregroundStyle(ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(fill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

private func letterLockHint(_ letter: Letter) -> String {
    if letter.unlockOnPartnerBind { return "时间胶囊 · 绑定另一半后解锁" }
    if let unlockAt = letter.unlockAt?.nilIfEmpty { return "时间胶囊 · \(String(unlockAt.prefix(10))) 解锁" }
    return "时间胶囊 · 尚未解锁"
}

private func letterLockDetail(_ letter: Letter) -> String {
    if letter.unlockOnPartnerBind { return "这封时间胶囊将在绑定另一半以后自动开启。" }
    if let unlockAt = letter.unlockAt?.nilIfEmpty { return "这封时间胶囊将在 \(String(unlockAt.prefix(10))) 解锁。" }
    return "这封时间胶囊尚未解锁。"
}

struct LetterRoute: Identifiable {
    var letter: Letter
    var animate: Bool
    var id: String { letter.id }
}

struct LetterDetailSheet: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @State var letter: Letter
    var playOpenAnimation: Bool
    @State private var confirmDelete = false
    @State private var lift: CGFloat = 0
    @State private var flap: CGFloat = 0
    @State private var showContent = false
    @State private var contentAlpha: Double = 0

    init(letter: Letter, playOpenAnimation: Bool) {
        self.playOpenAnimation = playOpenAnimation
        _letter = State(initialValue: letter)
        let animate = playOpenAnimation && letter.isUnlocked
        _showContent = State(initialValue: !animate)
        _contentAlpha = State(initialValue: animate ? 0 : 1)
    }

    var body: some View {
        let mine = letter.senderId == repository.session.user?.id
        ZStack {
            mood.background.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").foregroundStyle(mood.accent)
                            .frame(width: 48, height: 48).contentShape(Rectangle())
                    }
                    .accessibilityLabel("返回")
                    Spacer()
                    if mine {
                        Button { confirmDelete = true } label: {
                            Image(systemName: "trash").foregroundStyle(Color(hex: 0xC45C5C))
                                .frame(width: 48, height: 48).contentShape(Rectangle())
                        }
                        .accessibilityLabel("删除信件")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                ZStack(alignment: .top) {
                    if playOpenAnimation && letter.isUnlocked && contentAlpha < 0.95 {
                        envelope.padding(.top, 48)
                    }
                    if showContent {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: 8) {
                                    Text(letter.type == "instant" ? "Instant" : "Time Capsule")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(mood.soft)
                                    if mine, let status = letter.deliveryStatus {
                                        Text(status == "read" ? "已阅" : "已寄")
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(status == "read" ? mood.soft : mood.stone)
                                    }
                                }
                                Text(letter.title)
                                    .font(.system(size: 28, design: .serif))
                                    .foregroundStyle(mood.accent)
                                    .padding(.top, 16)
                                Text("\(letter.senderNickname) · \(String(letter.createdAt.prefix(10)))")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(mood.stone)
                                    .padding(.top, 10)
                                if letter.isUnlocked {
                                    Text(letter.content ?? "")
                                        .font(.system(.body, design: .serif))
                                        .foregroundStyle(mood.accent.opacity(0.88))
                                        .lineSpacing(8)
                                        .padding(.top, 28)
                                } else {
                                    VStack(spacing: 12) {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 36))
                                            .foregroundStyle(mood.stone.opacity(0.45))
                                        Text(letterLockDetail(letter))
                                            .font(.system(size: 15))
                                            .foregroundStyle(mood.stone)
                                            .multilineTextAlignment(.center)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 32)
                                }
                            }
                            .padding(.horizontal, 22)
                            .padding(.top, 12)
                            .padding(.bottom, 40)
                        }
                        .opacity(contentAlpha)
                    }
                }
            }
            .loverReadableWidth()
        }
        .task(id: reduceMotion) { await play() }
        .overlay { LoverNoticeBanner() }
        .alert("确认删除", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                Task {
                    do {
                        try await repository.deleteLetter(id: letter.id)
                        dismiss()
                    } catch {
                        notices.error((error as? BackendError)?.message ?? "删除失败")
                    }
                }
            }
        } message: {
            Text("删除后无法恢复，确定要删除这封信吗？")
        }
    }

    private var envelope: some View {
        VStack(spacing: 0) {
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 18)
                    .fill(mood.soft.opacity(0.35))
                Image(systemName: "heart.fill").foregroundStyle(mood.soft)
            }
            .frame(width: 200, height: 140)
            .scaleEffect(x: 1, y: 1 - 0.25 * flap, anchor: .bottom)
            .rotationEffect(.degrees(-8 * flap))
            .offset(y: -36 * flap)
            .opacity(1 - 0.85 * flap)
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 0)
                    .fill(Color.white.opacity(0.96))
                Image(systemName: "envelope.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(mood.soft.opacity(0.55))
            }
            .frame(width: 200, height: 120)
            Text("正在拆开信件…")
                .font(.system(size: 15))
                .foregroundStyle(mood.stone)
                .padding(.top, 18)
        }
        .offset(y: -12 * lift)
        .scaleEffect(0.96 + 0.04 * lift)
    }

    private func play() async {
        guard playOpenAnimation, letter.isUnlocked, !reduceMotion else {
            showContent = true
            contentAlpha = 1
            return
        }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.42)) { lift = 1 }
        do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.65)) { flap = 1 }
        do { try await Task.sleep(for: .milliseconds(830)) } catch { return }
        showContent = true
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.48)) { contentAlpha = 1 }
    }
}

struct UnreadMediaSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @State private var items: [MediaItem] = []
    @State private var nextCursor: String?
    @State private var loading = true
    @State private var loadingMore = false
    @State private var totalCount = 0
    var onMedia: (MediaItem) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView()
                } else if items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bell").font(.system(size: 32))
                        Text("对方的新时光会出现在这里").font(.system(size: 14))
                    }
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(items) { item in
                                Button {
                                    onMedia(item)
                                    dismiss()
                                } label: {
                                    unreadRow(item)
                                }
                                .buttonStyle(.plain)
                            }
                            Group {
                                if let nextCursor {
                                    ProgressView()
                                        .task(id: nextCursor) { await loadMore(cursor: nextCursor) }
                                } else {
                                    Text("没有更多未读").font(.system(size: 13)).foregroundStyle(mood.stone)
                                }
                            }
                            .frame(height: 48)
                        }
                        .padding(.horizontal, 18)
                        .padding(.bottom, 28)
                        .frame(maxWidth: 600)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(mood.background)
            .navigationTitle("未读时光")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(mood.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text("未读时光").font(.system(size: 17, weight: .semibold)).foregroundStyle(mood.accent)
                        Text(totalCount > 0 ? "共 \(totalCount) 条对方更新" : "暂无未读")
                            .font(.system(size: 12))
                            .foregroundStyle(mood.stone)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if !items.isEmpty {
                        Button("全部已读") {
                            Task {
                                await repository.markAllMediaRead()
                                items = []
                                totalCount = 0
                            }
                        }
                        .foregroundStyle(mood.soft)
                    }
                }
            }
        }
        .task { await loadFirstPage() }
    }

    private func unreadRow(_ item: MediaItem) -> some View {
        HStack(spacing: 12) {
            ZStack {
                mood.soft.opacity(0.12)
                Image(systemName: "photo.on.rectangle").foregroundStyle(mood.stone)
                RemoteImage(urlString: item.cover?.previewURL, cacheKey: item.cover?.assetId)
                if item.cover?.type == "video" {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(.black.opacity(0.35), in: Circle())
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.caption.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未读时光" : item.caption)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(mood.accent)
                    .lineLimit(2)
                Text(String(item.mediaDate.prefix(10)))
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Circle().fill(Color(hex: 0xE53935)).frame(width: 8, height: 8)
                .accessibilityHidden(true)
        }
        .padding(10)
        .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }

    private func loadFirstPage() async {
        loading = true
        defer { loading = false }
        guard let page = await repository.fetchUnreadMediaPage(cursor: nil) else { return }
        var snapshot = page.items ?? []
        var cursor = page.nextCursor
        var completeSnapshot = true
        var visited = Set<String>()
        while let current = cursor {
            guard !Task.isCancelled else { return }
            guard visited.insert(current).inserted else {
                completeSnapshot = false
                break
            }
            guard let next = await repository.fetchUnreadMediaPage(cursor: current) else {
                completeSnapshot = false
                break
            }
            let existing = Set(snapshot.map(\.id))
            snapshot.append(contentsOf: (next.items ?? []).filter { !existing.contains($0.id) })
            cursor = next.nextCursor
        }
        items = snapshot
        nextCursor = nil
        totalCount = page.count ?? 0
        if !items.isEmpty && completeSnapshot {
            await repository.markAllMediaRead()
        }
    }

    private func loadMore(cursor: String) async {
        guard !loadingMore else { return }
        loadingMore = true
        defer { loadingMore = false }
        guard let page = await repository.fetchUnreadMediaPage(cursor: cursor) else {
            nextCursor = nil
            return
        }
        let existing = Set(items.map(\.id))
        items.append(contentsOf: (page.items ?? []).filter { !existing.contains($0.id) })
        nextCursor = page.nextCursor
        totalCount = page.count ?? totalCount
    }
}

struct GalleryFile: Transferable {
    var file: LocalMediaFile
    var isVideo: Bool

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { input in
            GalleryFile(file: try LocalMediaFile(source: input.file), isVideo: false)
        }
        FileRepresentation(importedContentType: .movie) { input in
            guard let size = try input.file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= TimelineDraftStore.videoLimit else {
                throw BackendError(code: "SIZE", message: "视频不能超过 200 MB")
            }
            return GalleryFile(file: try LocalMediaFile(source: input.file), isVideo: true)
        }
    }

    static func photoJPEG(_ item: PhotosPickerItem, longEdge: Int = 2048) async -> Data? {
        guard let value = try? await item.loadTransferable(type: GalleryFile.self),
              !Task.isCancelled, !value.isVideo else { return nil }
        return withExtendedLifetime(value) {
            DisplayImageFit.thumbnail(at: value.file.url, longEdge: longEdge)?.jpegData(compressionQuality: 0.86)
        }
    }

    /// 先出预览，再做压缩和摘要。预览一就绪就回调，页面不用等整批处理完。
    static func prepare(
        _ item: PhotosPickerItem,
        onPreview: @escaping @Sendable (Data, Bool) async -> Void
    ) async throws -> PickedMedia {
        guard let value = try await item.loadTransferable(type: GalleryFile.self) else {
            throw CocoaError(.fileReadUnknown)
        }
        try Task.checkCancellation()
        let thumbnail: Data?
        var takenAt = accessibleAssetDate(item.itemIdentifier)
        if value.isVideo {
            let info = await videoMetadata(url: value.file.url)
            takenAt = takenAt ?? info.takenAt
            thumbnail = info.thumbnail
        } else {
            thumbnail = await Task.detached(priority: .userInitiated) {
                DisplayImageFit.previewJPEG(at: value.file.url)
            }.value
        }
        guard let thumbnail else {
            throw BackendError(code: "PREVIEW", message: "无法生成预览，请换一张照片或视频")
        }
        await onPreview(thumbnail, value.isVideo)
        try Task.checkCancellation()
        let identifier = item.itemIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await value.finish(identifier: identifier?.isEmpty == false ? identifier : nil, thumbnail: thumbnail, takenAt: takenAt)
    }

    private func finish(identifier: String?, thumbnail: Data, takenAt knownDate: Date?) async throws -> PickedMedia {
        var selected = file
        var takenAt = knownDate
        if !isVideo {
            let prepared = try await Task.detached(priority: .utility) {
                try autoreleasepool {
                    let data = try Data(contentsOf: file.url, options: .mappedIfSafe)
                    let date = knownDate ?? GalleryFile.imageTakenDate(data)
                    let fitted = DisplayImageFit.fit(data)
                    let stored = fitted == data ? file : try LocalMediaFile(image: fitted)
                    return (stored, date)
                }
            }.value
            selected = prepared.0
            takenAt = prepared.1
        }
        let payload = MediaPayload.file(selected)
        let original = MediaPayload.file(file)
        let digests = try await Task.detached(priority: .utility) {
            (try payload.digest(), try original.digest())
        }.value
        return PickedMedia(
            payload: payload, filename: isVideo ? "clip.mp4" : "photo.jpg",
            mime: isVideo ? "video/mp4" : "image/jpeg", isVideo: isVideo,
            thumbnailJPEG: thumbnail, sourceIdentifier: identifier,
            contentDigest: digests.0, sourceDigest: digests.1, takenAt: takenAt, ready: true
        )
    }

    private static func accessibleAssetDate(_ identifier: String?) -> Date? {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited, let identifier else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject?.creationDate
    }

    static func imageTakenDate(_ data: Data) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else { return nil }
        let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
        let candidates = [
            exif?[kCGImagePropertyExifDateTimeOriginal as String] as? String,
            tiff?[kCGImagePropertyTIFFDateTime as String] as? String,
            exif?[kCGImagePropertyExifDateTimeDigitized as String] as? String
        ]
        return candidates.compactMap { $0.flatMap(parseExifDate) }.first
    }

    static func parseExifDate(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.isLenient = false
        return formatter.date(from: String(raw.prefix(19)))
    }

    static func videoMetadata(_ data: Data) async -> (thumbnail: Data?, takenAt: Date?) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lover-picker-\(UUID().uuidString).mp4")
        guard (try? data.write(to: url, options: .atomic)) != nil else { return (nil, nil) }
        defer { try? FileManager.default.removeItem(at: url) }
        return await videoMetadata(url: url)
    }

    static func videoMetadata(url: URL) async -> (thumbnail: Data?, takenAt: Date?) {
        let asset = AVURLAsset(url: url)
        var takenAt: Date?
        if let metadata = try? await asset.load(.creationDate) {
            takenAt = try? await metadata.load(.dateValue)
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1024, height: 1024)
        var image = try? await generator.image(at: CMTime(seconds: 0.2, preferredTimescale: 600))
        if image == nil, !Task.isCancelled { image = try? await generator.image(at: .zero) }
        let thumbnail = image.flatMap { UIImage(cgImage: $0.image).jpegData(compressionQuality: 0.72) }
        return (thumbnail, takenAt)
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

func dateFromDay(_ raw: String) -> Date? {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = .current
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.date(from: String(raw.prefix(10)))
}
