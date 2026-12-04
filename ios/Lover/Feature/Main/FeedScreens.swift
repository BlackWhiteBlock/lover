import AVFoundation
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
                Text("请到「我们」中设置").foregroundStyle(mood.stone)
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
        .padding(28)
        .background(
            LinearGradient(colors: [mood.blush, mood.peach.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 34, style: .continuous)
        )
        .padding(.horizontal, 20)
    }
}

struct QuoteCard: View {
    @Environment(\.mood) private var mood
    var quote: DailyQuote?

    var body: some View {
        let fallback = mood.solo ? "把今天过成日记里值得留下的一页。" : "平凡的日子，因为有你，每一天都值得被记住。"
        let raw = quote?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let text = raw.isEmpty ? fallback : raw
        VStack(alignment: .leading, spacing: 12) {
            Text("每日寄语").font(.system(size: 10, weight: .light)).tracking(4).foregroundStyle(mood.soft.opacity(0.8))
            Text(text).font(.system(size: 14)).foregroundStyle(mood.stone.opacity(0.9)).lineSpacing(4)
            if let author = quote?.author?.trimmingCharacters(in: .whitespacesAndNewlines), !author.isEmpty {
                Text("— \(author)").font(.system(size: 10)).tracking(2).foregroundStyle(mood.stone.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(
            LinearGradient(colors: [mood.blush.opacity(0.95), mood.solo ? mood.softSurface : .white, mood.peach.opacity(mood.solo ? 0.55 : 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 40, style: .continuous)
        )
        .padding(.horizontal, 20)
    }
}

struct GlimpseStrip: View {
    @Environment(\.mood) private var mood
    var media: [MediaItem]
    var onMedia: (MediaItem) -> Void
    var onAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("近期掠影").foregroundStyle(mood.accent.opacity(0.55))
                Spacer()
                if !media.isEmpty {
                    Button("查看全部 →", action: onAll).font(.system(size: 12)).foregroundStyle(mood.stone.opacity(0.55))
                }
            }
            .padding(.horizontal, 22)
            if media.isEmpty {
                Text("还没有影像，存下第一个瞬间吧")
                    .font(.system(size: 14))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(media.prefix(8)) { item in
                            Button { onMedia(item) } label: {
                                RemoteImage(urlString: item.cover?.previewURL)
                                    .frame(width: 140, height: 180)
                                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }
}

struct RemoteImage: View {
    var urlString: String?

    var body: some View {
        if let urlString, let url = URL(string: urlString) {
            AsyncImage(url: url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    Color.black.opacity(0.06)
                }
            }
        } else {
            Color.black.opacity(0.06)
        }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    PageHeader(title: solo ? "时光" : "相爱时光", subtitle: solo ? "Quiet Moments" : "Visual Memories")
                    if !solo {
                        Button { onUnread() } label: {
                            Text(repository.session.mediaUnread > 0 ? "\(repository.session.mediaUnread)" : "未读")
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(mood.blush, in: Capsule())
                        }
                        .padding(.trailing, 18)
                    }
                }
                if !repository.session.mediaYears.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            yearChip(nil, title: "全部")
                            ForEach(repository.session.mediaYears, id: \.self) { year in
                                yearChip(year, title: "\(year)年")
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                }
                ForEach(repository.session.pendingOutingMemories) { item in
                    Button { memory = item } label: {
                        Text("写下「\(item.placeName)」的时光")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(18)
                            .background(mood.blush.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 18)
                }
                if !repository.pendingMediaUploads.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(repository.pendingMediaUploads) { upload in
                                PendingMediaUploadCard(upload: upload)
                            }
                        }
                        .padding(.horizontal, 18)
                    }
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
        .sheet(item: $memory) { item in
            MemoryComposeSheet(memory: item)
        }
    }

    private func yearChip(_ year: Int?, title: String) -> some View {
        let on = repository.mediaYear == year
        return Button(title) {
            Task { await repository.refreshMedia(year: year) }
        }
        .font(.system(size: 13, weight: on ? .semibold : .regular))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(on ? mood.blush : mood.softSurface, in: Capsule())
    }
}

private struct PendingMediaUploadCard: View {
    @Environment(\.mood) private var mood
    let upload: PendingMediaUpload

    var body: some View {
        ZStack {
            if let image = UIImage(data: upload.previewData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                mood.blush
            }
            Color.black.opacity(0.52)
            VStack(spacing: 10) {
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: max(upload.progress, 0.04))
                        .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(min(Int(upload.progress * 100), 99))%")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                }
                .frame(width: 54, height: 54)
                Text(upload.phase)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(upload.total > 1 ? "\(upload.completed)/\(upload.total) · 后台上传中" : "后台上传中，可继续浏览")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(12)
        }
        .frame(width: 148, height: 185)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

struct AnniversaryPage: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var openCreate: Binding<Bool>
    @State private var editing: Anniversary?

    var body: some View {
        let solo = !repository.session.linked
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageHeader(title: solo ? "纪念日" : "爱的纪念日", subtitle: solo ? "Gentle Dates" : "Eternal Dates")
                if repository.session.anniversaries.isEmpty {
                    Text("把重要的日子珍藏在这里").foregroundStyle(mood.stone).frame(maxWidth: .infinity).padding(.top, 20)
                }
                ForEach(repository.session.anniversaries) { item in
                    AnniversaryCard(item: item) { editing = item }
                }
                Button { editing = Anniversary.empty } label: {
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
        .onChange(of: openCreate.wrappedValue) { _, open in
            if open {
                editing = .empty
                openCreate.wrappedValue = false
            }
        }
        .sheet(item: $editing) { item in
            AnniversaryEditor(item: item.id.isEmpty ? nil : item)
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
                if let coverURL, let url = URL(string: coverURL) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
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
                        .font(.system(size: 22, weight: .semibold, design: .serif))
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
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageHeader(title: solo ? "为爱信封" : "爱的信封", subtitle: solo ? "Letters to Love" : "Secret Letters")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LetterHistoryFilter.allCases, id: \.self) { option in
                            Button(option.rawValue) { Task { await selectFilter(option) } }
                                .font(.system(size: 12, weight: selectedFilter == option ? .semibold : .regular))
                                .foregroundStyle(selectedFilter == option ? mood.accent : mood.stone)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(selectedFilter == option ? mood.blush : mood.softSurface, in: Capsule())
                                .overlay {
                                    Capsule().stroke(
                                        selectedFilter == option ? mood.soft : mood.soft.opacity(0.25),
                                        lineWidth: 1
                                    )
                                }
                        }
                    }
                    .padding(.horizontal, 18)
                }
                if repository.session.letters.isEmpty {
                    Text(selectedFilter == .all ? "给 TA 写第一封信吧" : "这里还没有符合条件的信件")
                        .foregroundStyle(mood.stone)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                }
                ForEach(repository.session.letters) { letter in
                    Button { onLetter(letter) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(letter.title).font(.system(size: 18, weight: .semibold, design: .serif))
                            Text(letter.summary?.nilIfEmpty ?? (letter.isUnlocked ? "可以拆开" : "还未到日子")).foregroundStyle(mood.stone).lineLimit(2)
                            HStack {
                                Text(letter.senderNickname).font(.system(size: 12)).foregroundStyle(mood.stone)
                                if letter.senderId == repository.session.user?.id {
                                    Text(letter.deliveryStatus == "read" ? "已阅" : "已寄").font(.system(size: 12)).foregroundStyle(mood.soft)
                                } else if letter.isSealed(for: repository.session.user?.id) {
                                    Text("未拆").font(.system(size: 12)).foregroundStyle(mood.accent)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                        .background((letter.isSealed(for: repository.session.user?.id) ? mood.blush.opacity(0.45) : Color.white.opacity(0.94)), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 18)
                }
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
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var onAcceptedBind: (Bool) -> Void
    @State private var showBind = false
    @State private var spaceName = ""
    @State private var together = Date()
    @State private var confirm: String?
    @State private var showRelation = false
    @State private var reason = ""
    @State private var avatarItem: PhotosPickerItem?
    @State private var coverItem: PhotosPickerItem?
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
                VStack(alignment: .leading, spacing: 10) {
                    Text(session.spaceName?.nilIfEmpty ?? (solo ? "我的小宇宙" : "我们的小宇宙"))
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                    if let invite = session.incomingBinds.first(where: { !$0.id.isEmpty }) {
                        Text("\(invite.requesterNickname)邀请您绑定").foregroundStyle(mood.stone)
                        HStack {
                            Button("拒绝") { Task { await run { try await repository.rejectBind(id: invite.id) } } }
                            Button("同意") { Task { await acceptBind(invite) } }
                                .buttonStyle(LoverPrimaryButtonStyle())
                        }
                    } else if !hasPartner {
                        if let outgoing = session.outgoingBind, !outgoing.id.isEmpty {
                            Text("已向 \(outgoing.targetNickname.isEmpty ? outgoing.targetPhone : outgoing.targetNickname) 发送绑定邀请")
                            Button("取消请求") { Task { await run { try await repository.cancelBind(id: outgoing.id) } } }
                        } else {
                            Text("现在还没有我们喔，快去绑定另一半吧").foregroundStyle(mood.stone)
                            Button("绑定另一半") { showBind = true }.buttonStyle(LoverPrimaryButtonStyle())
                        }
                    } else if let partner {
                        Text("\(session.user?.nickname ?? "我") · \(partner.nickname)")
                        if let days = session.lovingDays { Text("在一起 \(days) 天").foregroundStyle(mood.stone) }
                    }
                    PhotosPicker(selection: $avatarItem, matching: .images) { Text("更换头像").foregroundStyle(mood.soft) }
                    if hasPartner {
                        PhotosPicker(selection: $coverItem, matching: .images) { Text("更换情侣合照").foregroundStyle(mood.soft) }
                        Button("清除合照") { Task { await run { try await repository.updateCoupleCover(data: nil, clear: true) } } }
                    }
                }
                .padding(20)
                .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 8) {
                    Text("空间名称")
                    TextField("空间名称", text: $spaceName)
                        .textFieldStyle(.roundedBorder)
                    Button("保存空间名") { Task { await run { try await repository.updateSpaceName(spaceName) } } }
                    if hasPartner {
                        DatePicker("在一起的日子", selection: $together, displayedComponents: .date)
                        Button("保存日期") { Task { await run { try await repository.updateTogetherDate(dayString(together)) } } }
                    }
                }
                .padding(.horizontal, 22)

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
                Color.clear.frame(height: 12)
            }
        }
        .onAppear {
            spaceName = session.spaceName ?? ""
            if let raw = session.togetherDate, let date = dateFromDay(raw) { together = date }
        }
        .sheet(isPresented: $showBind) {
            PhoneBindSheet()
        }
        .fullScreenCover(isPresented: $showRelation) {
            LeaveRelationshipPage(reason: $reason) { note in
                Task { await sendLeave(note) }
            }
        }
        .alert(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            if confirm == "cancel" {
                Button("先留着", role: .cancel) { confirm = nil }
                Button("收回申请") { Task { await confirmAction() } }
            } else if confirm == "confirm" {
                Button("我们继续") { Task { await rejectUnbind() } }
                Button("答应分开", role: .destructive) { Task { await confirmAction() } }
            } else if confirm == "delete" {
                Button("取消", role: .cancel) { confirm = nil }
                Button("注销", role: .destructive) { Task { await confirmAction() } }
            } else if confirm == "delete-blocked" {
                Button("知道了", role: .cancel) { confirm = nil }
            } else {
                Button("取消", role: .cancel) { confirm = nil }
                Button("确认") { Task { await confirmAction() } }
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
        .onChange(of: avatarItem) { _, item in
            guard let item else { return }
            Task {
                if let file = try? await item.loadTransferable(type: GalleryFile.self), !file.isVideo,
                   let image = UIImage(data: file.data), let jpeg = image.jpegData(compressionQuality: 0.86) {
                    await run { try await repository.updateAvatar(data: jpeg) }
                }
            }
        }
        .onChange(of: coverItem) { _, item in
            guard let item else { return }
            Task {
                if let file = try? await item.loadTransferable(type: GalleryFile.self), !file.isVideo,
                   let image = UIImage(data: file.data), let jpeg = image.jpegData(compressionQuality: 0.86) {
                    await run { try await repository.updateCoupleCover(data: jpeg, clear: false) }
                }
            }
        }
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
        case "delete-blocked": return "请先解除关系，再注销账号。"
        case "delete": return "注销后账号和其中的内容都会删掉，不能恢复。"
        default: return "退出后可再次使用手机号登录。"
        }
    }

    private func confirmAction() async {
        let action = confirm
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

    private func sendLeave(_ note: String) async {
        showRelation = false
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
            notices.info("绑定成功")
            onAcceptedBind(repository.session.needsTogetherDate)
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
        }
    }

    private func run(_ work: () async throws -> Void) async {
        do { try await work() } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").foregroundStyle(mood.soft)
                    }
                    Text("账号").font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(mood.soft)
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
            .padding(20)
        }
        .background(mood.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $showChangePhone) {
            ChangePhonePage(currentPhone: phone)
        }
        .fullScreenCover(isPresented: $showRelation) {
            LeaveRelationshipPage(reason: $reason) { note in
                showRelation = false
                Task { await leave(note) }
            }
        }
        .alert(confirmTitle, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            if confirm == "cancel" {
                Button("先留着", role: .cancel) { confirm = nil }
                Button("收回申请") { Task { await applyConfirm() } }
            } else if confirm == "confirm" {
                Button("我们继续") { Task { await keepTogether() } }
                Button("答应分开", role: .destructive) { Task { await applyConfirm() } }
            } else if confirm == "delete" {
                Button("取消", role: .cancel) { confirm = nil }
                Button("注销", role: .destructive) { Task { await applyConfirm() } }
            } else if confirm == "delete-blocked" {
                Button("知道了", role: .cancel) { confirm = nil }
            } else {
                Button("取消", role: .cancel) { confirm = nil }
                Button("确认") { Task { await applyConfirm() } }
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
        case "delete-blocked": return "请先解除关系，再注销账号。"
        case "delete": return "注销后账号和其中的内容都会删掉，不能恢复。"
        default: return "退出后可再次使用手机号登录。"
        }
    }

    private func settingLine(_ system: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: system).foregroundStyle(mood.soft)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(mood.ink)
                Text(detail).font(.footnote).foregroundStyle(mood.stone)
            }
            Spacer()
        }
        .padding(14)
        .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func applyConfirm() async {
        let action = confirm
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

    private func leave(_ note: String) async {
        do { try await repository.requestUnbinding(reason: note.nilIfEmpty) }
        catch { notices.error((error as? BackendError)?.message ?? "操作失败") }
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
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button {
                    if step == 1 { step = 0 } else { dismiss() }
                } label: {
                    Image(systemName: "chevron.left").foregroundStyle(mood.soft)
                }
                Text("修改手机号").font(.system(size: 28, weight: .semibold, design: .serif)).foregroundStyle(mood.soft)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(mood.background.ignoresSafeArea())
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
            notices.info("验证码已发送")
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
            notices.info("验证码已发送")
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
            notices.info("手机号已更换")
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
    var onSend: (String) -> Void
    @State private var ask = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("返回") { dismiss() }
                .foregroundStyle(mood.stone)
            Text("先别急着分开")
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .foregroundStyle(mood.accent)
                .padding(.top, 12)
            Text("这里是你们两个人的地方。日子、照片和信，都是一天一天放进来的。")
            Text("分开要两个人都点头。在对方同意之前，一切还和现在一样，也可以把申请收回。")
            Text("一旦分开，时光、信件和纪念日都还留着，但你们谁也打不开了。")
            TextField("想对对方说的话（可以不写）", text: $reason, axis: .vertical)
                .lineLimit(3...6)
                .padding(12)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Spacer()
            Button("我还是想申请分开") { ask = true }
                .font(.footnote)
                .foregroundStyle(mood.stone)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(mood.background)
        .alert("再留一留，好吗", isPresented: $ask) {
            Button("再留一留", role: .cancel) {}
            Button("送出申请", role: .destructive) { onSend(reason) }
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
                Spacer()
            }
            .padding(24)
            .navigationTitle("绑定另一半")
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
                    lookup = try await repository.lookupUser(phone: phone)
                } catch is CancellationError {
                    return
                } catch {
                    lookupFailed = true
                }
                lookingUp = false
            }
        }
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
                    RemoteImage(urlString: lookup.avatarUrl)
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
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
            notices.info("已发送绑定请求")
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

struct MediaComposeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    var existing: MediaItem?
    var onDeleted: () -> Void = {}
    @State private var caption = ""
    @State private var date = Date()
    @State private var cells: [MediaDraftCell] = []
    @State private var seeded = false
    @State private var busy = false
    @State private var confirmDelete = false

    private var isOwner: Bool {
        guard let existing else { return true }
        return existing.uploaderId == repository.session.user?.id
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(existing == nil ? (repository.session.linked ? "存下这些属于我们的时光" : "存下这一刻的时光") : "编辑时光")
                        .font(.system(size: 24, weight: .semibold, design: .serif))
                    if existing != nil {
                        Text(isOwner ? "可修改描述与媒体 · 长按拖动排序" : "仅可修改文字描述")
                            .font(.system(size: 13))
                            .foregroundStyle(mood.stone)
                    }
                    MediaDraftGrid(cells: $cells, canEdit: isOwner)
                    SoftField(label: "说明", text: $caption, placeholder: "写一句想留下的话", limit: 200)
                    if isOwner {
                        DatePicker("日期", selection: $date, displayedComponents: .date)
                    } else {
                        HStack {
                            Text("记录日期")
                            Spacer()
                            Text(existing?.mediaDate ?? "").foregroundStyle(mood.accent)
                        }
                        .padding()
                        .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 16))
                    }
                    Button(busy ? "保存中…" : "保存") { Task { await save() } }
                        .buttonStyle(LoverPrimaryButtonStyle())
                        .disabled(busy || cells.isEmpty)
                    if existing != nil && isOwner {
                        Button("删除这段时光", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                            .buttonStyle(.bordered)
                    }
                }
                .padding(20)
            }
            .navigationTitle("时光")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
        .onAppear {
            guard !seeded else { return }
            seeded = true
            caption = existing?.caption ?? ""
            if let raw = existing?.mediaDate, let parsed = dateFromDay(raw) { date = parsed }
            cells = (existing?.assets ?? []).sorted { $0.sortOrder < $1.sortOrder }.map { .remote($0) }
        }
        .alert("删除这段时光？", isPresented: $confirmDelete) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { Task { await deleteExisting() } }
        } message: {
            Text("将删除整条时光及其中的全部照片/视频，确认删除吗？")
        }
    }

    private func save() async {
        if existing == nil {
            let picks = cells.compactMap { cell -> PickedMedia? in
                if case .local(let pick) = cell { return pick }
                return nil
            }
            repository.enqueueMedia(picks: picks, caption: caption, date: dayString(date))
            dismiss()
            return
        }
        busy = true
        defer { busy = false }
        do {
            try await repository.saveMedia(
                id: existing?.id,
                caption: caption,
                date: isOwner ? dayString(date) : (existing?.mediaDate ?? dayString(date)),
                cells: cells,
                canEditAssets: isOwner
            )
            notices.info("已保存")
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "保存失败")
        }
    }

    private func deleteExisting() async {
        guard let id = existing?.id, isOwner else { return }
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

    var body: some View {
        NavigationStack {
            Group {
                if let offer, !offer.favorited {
                    VStack(spacing: 12) {
                        Text("这次去过了")
                            .font(.system(size: 12))
                            .foregroundStyle(mood.soft)
                        Text(offer.placeName.isEmpty ? memory.placeName : offer.placeName)
                            .font(.system(size: 28, weight: .semibold, design: .serif))
                            .foregroundStyle(mood.accent)
                            .multilineTextAlignment(.center)
                        if !offer.area.isEmpty {
                            Text(offer.area)
                                .font(.system(size: 15))
                                .foregroundStyle(mood.stone)
                        }
                        Text("要收进我们喜欢的地址吗？之后两个人都可以从这座城市的喜欢里挑选。")
                            .font(.system(size: 15))
                            .foregroundStyle(mood.stone)
                            .multilineTextAlignment(.center)
                            .padding(.top, 8)
                        Button(busy ? "保存中…" : "收藏我们喜欢的地址") {
                            Task { await keep(offer.placeId) }
                        }
                        .buttonStyle(LoverPrimaryButtonStyle())
                        .disabled(busy || offer.placeId.isEmpty)
                        .padding(.top, 12)
                        Button("先不收藏") { dismiss() }
                            .font(.system(size: 15))
                            .foregroundStyle(mood.stone)
                            .disabled(busy)
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("写下「\(memory.placeName)」的时光").font(.system(size: 22, design: .serif))
                            MediaDraftGrid(cells: $cells)
                            SoftField(label: "说明", text: $caption, limit: 200)
                            Button(busy ? "保存中…" : "完成这次时光") { Task { await save() } }
                                .buttonStyle(LoverPrimaryButtonStyle())
                                .disabled(busy)
                        }
                        .padding(20)
                    }
                }
            }
            .background(mood.background.ignoresSafeArea())
            .navigationTitle(offer == nil ? "出行回忆" : "我们喜欢的地址")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if offer == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                }
            }
        }
        .onAppear { caption = memory.caption }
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
        busy = true
        defer { busy = false }
        let picks = cells.compactMap { cell -> PickedMedia? in
            if case .local(let pick) = cell { return pick }
            return nil
        }
        do {
            if !memory.mediaItemId.isEmpty {
                try await repository.updateMedia(
                    id: memory.mediaItemId,
                    caption: caption,
                    date: memory.mediaDate.isEmpty ? dayString(Date()) : memory.mediaDate,
                    picks: picks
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
    @State private var confirmDelete = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(item == nil
                         ? (mood.solo ? "把重要的日子好好放进日历" : "把重要的日子好好放进我们的日历")
                         : "修改这个重要的日子")
                        .font(.system(size: 13))
                        .foregroundStyle(mood.stone)
                    HStack(spacing: 14) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(mood.soft)
                            .frame(width: 52, height: 52)
                            .background(.white.opacity(0.7), in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text("纪念类型").font(.system(size: 16, weight: .semibold)).foregroundStyle(mood.accent)
                            Text("年度会循环倒数，里程碑指向那天").font(.system(size: 13)).foregroundStyle(mood.stone)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(mood.blush.opacity(0.65), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    HStack(spacing: 10) {
                        anniversaryTypeButton("年度纪念", selected: yearly) { yearly = true }
                        anniversaryTypeButton("里程碑", selected: !yearly) { yearly = false }
                    }
                    SoftField(label: "纪念日名称", text: $title, placeholder: "例如：正式在一起", limit: 30)
                    DatePicker("纪念日期", selection: $date, displayedComponents: .date)
                        .tint(mood.soft)
                        .padding(.horizontal, 14)
                        .frame(height: 52)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(mood.softOutline)
                        }
                    Button(busy ? "保存中…" : "保存") { Task { await save() } }
                        .buttonStyle(LoverPrimaryButtonStyle())
                        .disabled(!canSave)
                    if item != nil {
                        Button("删除此纪念日") { confirmDelete = true }
                            .foregroundStyle(mood.error)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .overlay {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(mood.error.opacity(0.5))
                            }
                            .disabled(busy)
                            .padding(.top, 12)
                    }
                }
                .padding(20)
            }
            .background(mood.background)
            .navigationTitle(item == nil ? "新建纪念日" : "编辑纪念日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("返回") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { Task { await save() } }.disabled(!canSave)
                }
            }
        }
        .onAppear {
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

    private func anniversaryTypeButton(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(label, action: action)
            .font(.system(size: 14))
            .foregroundStyle(selected ? mood.soft : mood.stone)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(selected ? mood.blush : Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? mood.soft.opacity(0.35) : mood.softOutline)
            }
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
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @State private var title = ""
    @State private var content = ""
    @State private var instant = true
    @State private var unlock = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    @State private var onBind = false

    var body: some View {
        let linked = repository.session.linked
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("写给 TA").font(.system(size: 24, design: .serif))
                    Text(instant ? "即刻送达的一封情书" : "封存到未来的时间胶囊").foregroundStyle(.secondary)
                    HStack {
                        Button("即时信") { if linked { instant = true } }.disabled(!linked)
                        Button("时间胶囊") { instant = false }
                    }
                    if !linked { Text("未绑定另一半时，只能写时间胶囊").font(.system(size: 13)).foregroundStyle(.secondary) }
                    SoftField(label: "标题", text: $title, limit: 40)
                    Text("正文").font(.system(size: 13)).foregroundStyle(.secondary)
                    TextEditor(text: $content).frame(minHeight: 160).overlay { RoundedRectangle(cornerRadius: 16).stroke(.gray.opacity(0.2)) }
                    if !instant {
                        Toggle("对方和我绑定后拆开", isOn: $onBind)
                        if !onBind { DatePicker("拆信日期", selection: $unlock, displayedComponents: .date) }
                    }
                    Button(instant ? "寄出" : "封存") { Task { await save() } }
                        .buttonStyle(LoverPrimaryButtonStyle())
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(20)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
        .onAppear { instant = linked }
    }

    private func save() async {
        do {
            try await repository.addLetter(
                title: title,
                content: content,
                type: instant ? "instant" : "capsule",
                unlockDate: onBind ? nil : dayString(unlock),
                unlockOnBind: onBind
            )
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "寄出失败")
        }
    }
}

struct LetterRoute: Identifiable {
    var letter: Letter
    var animate: Bool
    var id: String { letter.id }
}

struct LetterDetailSheet: View {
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
                    }
                    Spacer()
                    if mine {
                        Button { confirmDelete = true } label: {
                            Image(systemName: "trash").foregroundStyle(Color(hex: 0xC45C5C))
                        }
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
                            VStack(alignment: .leading, spacing: 14) {
                                Text(letter.type == "instant" ? "Instant" : "Time Capsule")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(mood.soft)
                                Text(letter.title).font(.system(size: 28, design: .serif))
                                Text(letter.senderNickname).foregroundStyle(mood.stone)
                                if !letter.isUnlocked {
                                    Text(letter.unlockOnPartnerBind ? "和对方绑定后才能拆开" : "还未到拆信的日子")
                                        .foregroundStyle(mood.stone)
                                } else {
                                    Text(letter.content ?? "").font(.system(size: 16)).lineSpacing(6)
                                }
                                if mine { Text(letter.deliveryStatus == "read" ? "已阅" : "已寄").foregroundStyle(mood.soft) }
                            }
                            .padding(22)
                        }
                        .opacity(contentAlpha)
                    }
                }
            }
        }
        .task { await play() }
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
        guard playOpenAnimation, letter.isUnlocked else {
            showContent = true
            contentAlpha = 1
            return
        }
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.42)) { lift = 1 }
        try? await Task.sleep(for: .milliseconds(420))
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.65)) { flap = 1 }
        try? await Task.sleep(for: .milliseconds(830))
        showContent = true
        withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.48)) { contentAlpha = 1 }
    }
}

struct UnreadMediaSheet: View {
    @Environment(\.dismiss) private var dismiss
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
                    ContentUnavailableView(
                        "暂无未读时光",
                        systemImage: "bell.slash",
                        description: Text("对方的新时光会出现在这里")
                    )
                } else {
                    List {
                        ForEach(items) { item in
                            Button {
                                onMedia(item)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.caption.isEmpty ? "未读时光" : item.caption)
                                    Text(item.mediaDate).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        HStack {
                            Spacer()
                            if let nextCursor {
                                ProgressView()
                                    .task(id: nextCursor) { await loadMore(cursor: nextCursor) }
                            } else {
                                Text("没有更多未读").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("未读时光")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("全部已读") {
                        Task {
                            await repository.markAllMediaRead()
                            items = []
                        }
                    }
                }
            }
        }
        .task { await loadFirstPage() }
    }

    private func loadFirstPage() async {
        loading = true
        defer { loading = false }
        guard let page = await repository.fetchUnreadMediaPage(cursor: nil) else { return }
        var snapshot = page.items ?? []
        var cursor = page.nextCursor
        var completeSnapshot = true
        while let current = cursor {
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
    var data: Data
    var isVideo: Bool

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            GalleryFile(data: data, isVideo: false)
        }
        DataRepresentation(importedContentType: .movie) { data in
            GalleryFile(data: data, isVideo: true)
        }
    }

    static func load(_ items: [PhotosPickerItem]) async -> [PickedMedia] {
        var result: [PickedMedia] = []
        for item in items.prefix(20) {
            guard let file = try? await item.loadTransferable(type: GalleryFile.self) else { continue }
            let video = file.isVideo
            result.append(PickedMedia(
                data: file.data,
                filename: video ? "clip.mp4" : "photo.jpg",
                mime: video ? "video/mp4" : "image/jpeg",
                isVideo: video,
                thumbnailJPEG: video ? videoThumbnailJPEG(file.data) : nil
            ))
        }
        return result
    }

    private static func videoThumbnailJPEG(_ data: Data) -> Data? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lover-picker-\(UUID().uuidString).mp4")
        guard (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        defer { try? FileManager.default.removeItem(at: url) }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        guard let cgImage = try? generator.copyCGImage(
            at: CMTime(seconds: 0.2, preferredTimescale: 600),
            actualTime: nil
        ) else { return nil }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.72)
    }
}

extension Anniversary {
    static var empty: Anniversary {
        let data = #"{"id":"","title":"","date":"","type":"yearly"}"#.data(using: .utf8)!
        return (try? JSONDecoder().decode(Anniversary.self, from: data))!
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
