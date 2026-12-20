import SwiftUI
import Combine

enum MainTab: String, CaseIterable, Identifiable {
    case home, timeline, anniversary, letters, profile
    var id: String { rawValue }

    func title(solo: Bool) -> String {
        switch self {
        case .home: return "空间"
        case .timeline: return "时光"
        case .anniversary: return "纪念"
        case .letters: return "信封"
        case .profile: return solo ? "我" : "我们"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "heart.fill"
        case .timeline: return "photo.on.rectangle.angled"
        case .anniversary: return "calendar"
        case .letters: return "envelope.fill"
        case .profile: return "person.fill"
        }
    }
}

struct MainShellView: View {
    @Environment(\.mood) private var mood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @State private var tab = MainTab.home
    @State private var mediaDetail: MediaItem?
    @State private var letterRoute: LetterRoute?
    @State private var showUnread = false
    @State private var unreadSelection: MediaItem?
    @State private var showMediaCompose = false
    @State private var pendingPartnerMediaId: String?
    @State private var showLetterCompose = false
    @State private var openAnniversary = false
    @State private var showOuting = false
    @State private var postponedBindIds: Set<String> = []
    @State private var showTogetherDatePrompt = false
    @State private var togetherDraft = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
    @State private var savingTogetherDate = false

    private var solo: Bool { !repository.session.linked }

    var body: some View {
        NavigationStack {
        ZStack(alignment: .bottom) {
            mood.background.ignoresSafeArea()
            Group {
                switch tab {
                case .home:
                    HomeShellPage(
                        onTimeline: { tab = .timeline },
                        onMedia: { mediaDetail = $0 },
                        onOuting: { showOuting = true },
                        onSetTogether: { showTogetherDatePrompt = true }
                    )
                case .timeline:
                    TimelinePage(onMedia: { mediaDetail = $0 }, onUnread: { showUnread = true })
                case .anniversary:
                    AnniversaryPage(openCreate: $openAnniversary)
                case .letters:
                    LettersPage(onLetter: { item in
                        Task { await openLetter(item) }
                    })
                case .profile:
                    ProfilePage { needsTogetherDate in
                        showTogetherDatePrompt = needsTogetherDate
                    }
                }
            }
            .id(tab)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: tab)
            .frame(maxWidth: 600, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 96)
            if tab == .timeline || tab == .anniversary || tab == .letters {
                HStack {
                    Spacer()
                    Button {
                        if tab == .letters { showLetterCompose = true }
                        else if tab == .timeline { showMediaCompose = true }
                        else { openAnniversary = true }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 56, height: 56)
                            .background(mood.soft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .shadow(color: mood.accent.opacity(0.2), radius: 6, y: 3)
                    }
                    .buttonStyle(LoverPressStyle())
                    .accessibilityLabel(tab == .letters ? "写信" : tab == .timeline ? "创建时光" : "创建纪念日")
                    .padding(.trailing, 22)
                    .padding(.bottom, 108)
                }
                .frame(maxWidth: 600, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            tabBar.frame(maxWidth: 600)
            AppUpdateHost()
            if tab == .home && repository.session.linked {
                OutingEntryBall(
                    color: mood.soft,
                    glowing: repository.session.currentOuting?.role == "recipient"
                        && repository.session.currentOuting?.status == "pending",
                    onOpen: { showOuting = true }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            }
            if showTogetherDatePrompt {
                togetherDatePrompt
            }
        }
        .onChange(of: repository.session.accessToken) { _, token in
            if token == nil { tab = .home }
        }
        .onChange(of: repository.session.user?.id) { _, _ in
            postponedBindIds = []
        }
        .task(id: repository.session.outgoingBind?.id) {
            guard repository.session.outgoingBind?.id.isEmpty == false, !repository.session.linked else { return }
            while !Task.isCancelled && !repository.session.linked {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                await repository.refreshSessionQuietly()
            }
        }
        .alert("收到绑定邀请", isPresented: incomingBindPrompt) {
            Button("暂时不处理", role: .cancel) {
                postponeIncomingBind()
            }
            Button("马上去") {
                postponeIncomingBind()
                tab = .profile
            }
        } message: {
            Text("有一个来自「\(incomingInviterLabel)」的绑定邀请，请及时到「我」里去处理")
        }
        .onChange(of: tab) { _, selected in
            guard selected == .timeline else { return }
            Task {
                await repository.refreshMediaYears()
                await repository.refreshMediaUnread()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        // divergence：详情与编辑使用原生导航层级，独立创作保留全屏模态。
        .navigationDestination(isPresented: Binding(get: { mediaDetail != nil }, set: { if !$0 { mediaDetail = nil } })) {
            if let mediaDetail { MediaDetailSheet(item: mediaDetail).toolbar(.hidden, for: .navigationBar) }
        }
        .navigationDestination(isPresented: Binding(get: { letterRoute != nil }, set: { if !$0 { letterRoute = nil } })) {
            if let route = letterRoute {
                LetterDetailSheet(letter: route.letter, playOpenAnimation: route.animate)
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .fullScreenCover(isPresented: $showOuting) { OutingPlayView() }
        .sheet(isPresented: $showUnread, onDismiss: {
            if let selected = unreadSelection {
                unreadSelection = nil
                mediaDetail = selected
            }
        }) { UnreadMediaSheet { unreadSelection = $0 } }
        .fullScreenCover(isPresented: $showMediaCompose, onDismiss: openPartnerTimelineIfNeeded) {
            MediaComposeSheet(existing: nil, onOpenPartner: { pendingPartnerMediaId = $0 })
        }
        .fullScreenCover(isPresented: $showLetterCompose) { LetterComposeSheet() }
        .onAppear { applyPushTarget(repository.pendingPushTarget) }
        .onChange(of: repository.pendingPushTarget) { _, target in
            applyPushTarget(target)
        }
        }
    }

    private func applyPushTarget(_ target: String?) {
        guard let target, !target.isEmpty else { return }
        repository.pendingPushTarget = nil
        LoverPush.pendingTarget = nil
        switch target {
        case "timeline":
            showOuting = false
            tab = .timeline
        case "letters":
            showOuting = false
            tab = .letters
        case "anniversaries":
            showOuting = false
            tab = .anniversary
        case "outings":
            tab = .home
            showOuting = true
        default:
            break
        }
    }

    private var incomingBind: IncomingBind? {
        guard !repository.session.linked, tab != .profile else { return nil }
        return repository.session.incomingBinds.first { !$0.id.isEmpty }
    }

    private var incomingBindPrompt: Binding<Bool> {
        Binding(
            get: {
                guard let incomingBind else { return false }
                return !postponedBindIds.contains(incomingBind.id)
            },
            set: { presented in
                if !presented { postponeIncomingBind() }
            }
        )
    }

    private var incomingInviterLabel: String {
        guard let incomingBind else { return "对方(????)" }
        let nickname = incomingBind.requesterNickname.isEmpty ? "对方" : incomingBind.requesterNickname
        let digits = incomingBind.requesterPhone.filter(\.isNumber)
        let suffix = digits.isEmpty ? "????" : String(digits.suffix(4))
        return "\(nickname)(\(suffix))"
    }

    private func postponeIncomingBind() {
        guard let incomingBind else { return }
        postponedBindIds.insert(incomingBind.id)
    }

    private func openPartnerTimelineIfNeeded() {
        guard let id = pendingPartnerMediaId else { return }
        pendingPartnerMediaId = nil
        Task {
            do {
                mediaDetail = try await repository.mediaDetail(id: id)
            } catch {
                notices.error("时光加载失败")
            }
        }
    }

    private var togetherDatePrompt: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture {}
            VStack(alignment: .leading, spacing: 16) {
                Text("设置在一起的日子？")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(mood.accent)
                Text("可以稍后在「我们」里再设置")
                    .foregroundStyle(mood.stone)
                LoverDateField(label: "在一起的那天", selection: $togetherDraft, maxDate: Date())
                HStack {
                    Spacer()
                    Button("跳过") {
                        showTogetherDatePrompt = false
                    }
                    .foregroundStyle(mood.stone)
                    Button(savingTogetherDate ? "保存中…" : "保存") {
                        Task { await saveTogetherDate() }
                    }
                    .disabled(savingTogetherDate)
                    .foregroundStyle(mood.soft)
                }
            }
            .padding(24)
            .background(mood.background, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 28)
            .shadow(color: .black.opacity(0.16), radius: 24, y: 8)
        }
        .zIndex(10)
    }

    private func saveTogetherDate() async {
        savingTogetherDate = true
        defer { savingTogetherDate = false }
        do {
            try await repository.updateTogetherDate(dayString(togetherDraft))
            notices.success("已保存")
            showTogetherDatePrompt = false
        } catch {
            notices.error((error as? BackendError)?.message ?? "操作失败")
        }
    }

    private func openLetter(_ item: Letter) async {
        if item.isSealed(for: repository.session.user?.id) {
            do {
                let opened = try await repository.openLetter(id: item.id)
                letterRoute = LetterRoute(letter: opened, animate: true)
            } catch {
                notices.error((error as? BackendError)?.message ?? "拆信失败")
            }
        } else {
            letterRoute = LetterRoute(letter: item, animate: false)
        }
    }

    private var lettersNeedAttention: Bool {
        LetterAttention.needsAttention(
            unreadCount: repository.session.letterUnread,
            letters: repository.session.letters,
            viewerId: repository.session.user?.id
        )
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { item in
                let selected = tab == item
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { tab = item }
                } label: {
                    VStack(spacing: 3) {
                            Image(systemName: item.symbol)
                            .font(.system(size: 24))
                            .scaleEffect(selected ? 1.06 : 1)
                            .foregroundStyle(selected ? mood.soft : mood.stone)
                            .overlay(alignment: .topTrailing) {
                                if (item == .timeline && repository.session.mediaUnread > 0) ||
                                    (item == .letters && lettersNeedAttention) {
                                    Circle().fill(Color(hex: 0xE53935)).frame(width: 8, height: 8).offset(x: 4, y: -2)
                                }
                            }
                        if selected {
                            Capsule()
                                .fill(mood.soft)
                                .frame(width: 12, height: 3)
                        } else {
                            Color.clear.frame(width: 12, height: 3)
                        }
                        Text(item.title(solo: solo))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(selected ? mood.soft : mood.stone)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 4)
        .background(
            (solo ? mood.softSurface : Color.white).opacity(0.96),
            in: RoundedRectangle(cornerRadius: 36, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .stroke(mood.softOutline.opacity(0.55), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }
}

private struct HomeShellPage: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var onTimeline: () -> Void
    var onMedia: (MediaItem) -> Void
    var onOuting: () -> Void
    var onSetTogether: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    LoverBrandRow()
                    Spacer()
                    dateBlock
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                JourneyCard(onUnset: onSetTogether)
                // 对齐安卓：邀约卡移到天数卡下方，多条待回应轮播 + 双角色 + acceptedFlash
                HomeInviteCarousel(onOuting: onOuting)
                QuoteCard(quote: repository.session.dailyQuote)
                GlimpseStrip(media: repository.session.media, onMedia: onMedia, onAll: onTimeline)
            }
            .padding(.bottom, 12)
        }
    }

    private var dateBlock: some View {
        let today = Date()
        let weekday = chineseWeekday(today)
        let calendar = Calendar.localGregorian
        let day = calendar.component(.day, from: today)
        let month = today.formatted(Date.FormatStyle(
            locale: Locale(identifier: "zh_CN"), calendar: calendar, timeZone: calendar.timeZone
        ).month(.wide))
        let year = calendar.component(.year, from: today)
        return VStack(alignment: .trailing, spacing: 1) {
            Text(weekday)
                .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .medium))
                .tracking(3)
                .foregroundStyle(mood.soft.opacity(0.85))
            Text("\(day)")
                .font(mood.solo ? LoverFont.garamond(30) : .system(size: 30, weight: .regular, design: .serif))
                .foregroundStyle(mood.accent.opacity(0.88))
            Text("\(month) · \(year)")
                .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .light))
                .tracking(1.2)
                .foregroundStyle(mood.stone.opacity(0.65))
        }
    }
}

private func chineseWeekday(_ date: Date) -> String {
    let map = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    let weekday = Calendar.current.component(.weekday, from: date)
    let index = (weekday + 5) % 7
    return map[index]
}

/// 首页「去哪玩」邀约轮播（对齐安卓 MainScreen）：
/// 多条待回应 5s 自动翻页 + 圆点指示；接受成功后成功条停留 2.5s 再收起（仅 pending→accepted 跳变触发，避免重进首页重复闪现）。
private struct HomeInviteCarousel: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    var onOuting: () -> Void
    @State private var visibleInviteID: String?
    @GestureState private var userDragging = false
    @State private var lastInteraction = Date()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var busy = false
    @State private var acceptedFlash: OutingInviteDTO?
    @State private var lastOutingStatus: String?
    // 退出动画期间保留最后一帧邀请列表，避免收起过程中内容空掉（对齐安卓 renderedInvites）
    @State private var renderedInvites: [OutingInviteDTO] = []

    private var pendings: [OutingInviteDTO] { repository.session.pendingOutings }

    private var displayInvites: [OutingInviteDTO] {
        if acceptedFlash != nil && pendings.isEmpty { return [] }
        return pendings.isEmpty ? renderedInvites : pendings
    }

    private var outingKey: String {
        let outing = repository.session.currentOuting
        return (outing?.id ?? "") + "|" + (outing?.status ?? "")
    }

    var body: some View {
        let invites = displayInvites
        let page = invites.firstIndex { $0.id == visibleInviteID } ?? 0
        let visible = !pendings.isEmpty || acceptedFlash != nil
        Group {
            if visible {
                VStack(spacing: 8) {
                    if !invites.isEmpty {
                        // divergence: 使用 iOS 原生分页滚动，卡片由内容决定高度。
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(invites, id: \.id) { invite in
                                    inviteCard(invite)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.horizontal, 20)
                                        .containerRelativeFrame(.horizontal)
                                        .id(invite.id)
                                }
                            }
                            .scrollTargetLayout()
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .scrollTargetBehavior(.paging)
                        .scrollPosition(id: $visibleInviteID)
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 1)
                                .updating($userDragging) { _, active, _ in active = true }
                                .onChanged { _ in lastInteraction = Date() }
                                .onEnded { _ in lastInteraction = Date() }
                        )
                        if invites.count > 1 {
                            HStack(spacing: 6) {
                                ForEach(invites.indices, id: \.self) { index in
                                    Circle()
                                        .fill(index == page ? mood.soft : mood.softOutline)
                                        .frame(width: 6, height: 6)
                                }
                            }
                        }
                    } else if let flash = acceptedFlash {
                        inviteCard(flash)
                            .padding(.horizontal, 20)
                    }
                }
                .padding(.vertical, 2)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: visible)
        .onAppear {
            renderedInvites = pendings
            visibleInviteID = displayInvites.first?.id
            syncFlash()
        }
        .onChange(of: outingKey) { _, _ in syncFlash() }
        .onChange(of: pendings.map(\.id)) { _, _ in
            if !pendings.isEmpty { renderedInvites = pendings }
            if !displayInvites.contains(where: { $0.id == visibleInviteID }) {
                visibleInviteID = displayInvites.first?.id
            }
        }
        .onChange(of: visibleInviteID) { _, _ in lastInteraction = Date() }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                let current = displayInvites
                guard current.count > 1, !userDragging, !busy, scenePhase == .active,
                      Date().timeIntervalSince(lastInteraction) >= 5 else { continue }
                let index = current.firstIndex { $0.id == visibleInviteID } ?? 0
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.9)) {
                    visibleInviteID = current[(index + 1) % current.count].id
                }
            }
        }
        .task(id: acceptedFlash?.id) {
            guard acceptedFlash != nil else { return }
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            acceptedFlash = nil
        }
    }

    private func inviteCard(_ invite: OutingInviteDTO) -> some View {
        // 待回应只展示邀约方头像：我发起显示我，对方发起显示对方（对齐安卓）
        let inviterIsMe = invite.role == "initiator"
        let partner = repository.session.members.first { $0.id != repository.session.user?.id }
        let nickname = (inviterIsMe ? repository.session.user?.nickname : partner?.nickname) ?? "TA"
        let avatarUrl = inviterIsMe ? repository.session.user?.avatarUrl : partner?.avatarUrl
        return OutingInviteCard(
            invite: invite,
            inviterNickname: nickname,
            inviterAvatarUrl: avatarUrl,
            busy: busy,
            onAccept: { act { try await repository.acceptOuting(id: invite.id) } },
            onDecline: { act { try await repository.declineOuting(id: invite.id) } },
            onCancel: { act { try await repository.cancelOuting(id: invite.id) } },
            onOpen: onOuting
        )
    }

    private func act(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            try? await work()
        }
    }

    private func syncFlash() {
        let outing = repository.session.currentOuting
        let previous = lastOutingStatus
        lastOutingStatus = outing?.status
        if let outing, outing.status == "accepted", previous == "pending" {
            acceptedFlash = outing
        }
    }
}
