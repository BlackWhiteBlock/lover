import CoreLocation
import SwiftUI
import UIKit

// 邀请勾选仍走同一接口：对方同意后由服务端决定是否创建待完成时光。
// divergence：喜欢、记录采用原生导航层级；补记使用独立创作页，浮球保留 UIKit 拖动和吸边。

struct OutingPlaceDTO: Decodable, Identifiable, Equatable {
    var id: String
    var city: String = "南京"
    var name: String
    var blurb: String = ""
    var note: String?
    var area: String = ""
    var address: String = ""
    var category: String = ""
    var latitude: Double?
    var longitude: Double?
    var imageUrl: String?
}

struct OutingPlacesPage: Decodable {
    var city: String = "南京"
    var places: [OutingPlaceDTO] = []
}

struct OutingCitiesPage: Decodable {
    var cities: [String] = []
}

struct OutingCategoryItem: Decodable {
    var name: String = ""
}

struct OutingCategoryPage: Decodable {
    var items: [OutingCategoryItem] = []
}

struct VisitedPlacesPage: Decodable {
    var placeIds: [String] = []
}

struct FavoritePlacesPage: Decodable {
    var items: [OutingPlaceDTO] = []
}

struct OutingInviteDTO: Decodable {
    var id: String
    var status: String = "pending"
    var role: String = ""
    var meetAt: String?
    var place: OutingPlaceDTO
}

struct CurrentOutingPage: Decodable {
    var invite: OutingInviteDTO?
}

/// 全部待回应邀约（含 role），供首页轮播与去哪玩页顶部待回应卡列表（对齐安卓 OutingPendingList）。
struct OutingPendingList: Decodable {
    var items: [OutingInviteDTO]?
}

struct PartnerActivityItem: Decodable {
    var id: String = ""
    var type: String = ""
    var title: String = ""
}

struct PartnerActivityPage: Decodable {
    var items: [PartnerActivityItem] = []
}

struct OutingHistoryItem: Decodable, Identifiable {
    var id: String
    var status: String = ""
    var role: String = ""
    var placeId: String = ""
    var placeName: String = ""
    var area: String = ""
    var address: String = ""
    var meetAt: String?
    var createdAt: String = ""
    var resolvedAt: String?
    var completedAt: String?
    /// 已发布时光的 id；未完成或只有未发布补记草稿时为空串（对齐安卓/鸿蒙）
    var mediaItemId: String = ""
    var imageUrl: String?
}

struct OutingHistoryPage: Decodable {
    var items: [OutingHistoryItem] = []
}

struct HereBody: Encodable {
    var latitude: Double
    var longitude: Double
}

struct HereAddress: Decodable {
    var city: String = ""
    var detail: String = ""
}

struct CreateOutingBody: Encodable {
    var placeId: String
    var recordMemory: Bool
    var meetAt: String
}

enum OutingClock {
    static func nextHour() -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        let soon = Date().addingTimeInterval(3600)
        return calendar.date(bySettingHour: calendar.component(.hour, from: soon), minute: 0, second: 0, of: soon) ?? soon
    }

    static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func dayLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    static func timeLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    static func fullLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy年M月d日 EEE"
        return formatter.string(from: date)
    }

    static func label(_ iso: String?) -> String? {
        guard let iso, let date = parse(iso) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    private static func parse(_ iso: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: iso) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: iso)
    }
}

struct EmptyJSON: Encodable {}

struct DiscardBody: Decodable {
    init() {}
    init(from decoder: Decoder) throws {}
}

private enum ClockSheet: String, Identifiable {
    case date
    case time
    var id: String { rawValue }
}

private enum FilterKind: String, Identifiable {
    case category
    case distance
    case city
    var id: String { rawValue }
}

struct OutingPlayView: View {
    @Environment(\.mood) private var mood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository

    @State private var places: [OutingPlaceDTO] = []
    @State private var categories: [String] = []
    @State private var visited: Set<String> = []
    @State private var favoriteIds: Set<String> = []
    @State private var fromFavorites = false
    @State private var category = ""
    @State private var city = "南京"
    @State private var cityQuery = ""
    @State private var cities: [String] = []
    @State private var skipVisited = false
    @State private var showSkipHint = false
    @State private var radiusKm: Int?
    @State private var here: CLLocationCoordinate2D?
    @State private var hereDetail = ""
    @State private var drawnId: String?
    @State private var seenIds: Set<String> = []
    @State private var recordMemory = true
    @State private var meetDate = OutingClock.nextHour()
    @State private var clockDraft = DateSelectionDraft()
    @State private var clockSheet: ClockSheet?
    @State private var openSheet: FilterKind?
    @State private var busy = false
    @State private var notice = ""
    @State private var showHistory = false
    @State private var showFavorites = false
    @State private var showNote = false
    @State private var noteText = ""
    @State private var composing = false
    @State private var showComplete = false
    @State private var completeTarget: PendingOutingMemory?
    private enum LocationIntent { case city, distance }
    @State private var locationIntent: LocationIntent?

    var body: some View {
        NavigationStack {
            outingContent
                .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private var outingContent: some View {
        let pool = drawPool
        let note = filterNote(pool: pool)
        let drawn = pool.first { $0.id == drawnId } ?? places.first { $0.id == drawnId }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                cityRow
                // 对齐安卓：新建/收起按钮置顶，有任一待回应或已约定卡时可见
                if !theirPending.isEmpty || !myPending.isEmpty || !upcomingPlans.isEmpty {
                    Button {
                        composing.toggle()
                    } label: {
                        Text(composing ? "收起" : "新建要约")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(mood.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .stroke(mood.softOutline, lineWidth: 1)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                if showDraw {
                    HStack(spacing: 10) {
                        choiceField("类型", value: category.isEmpty ? "全部" : category) {
                            openSheet = .category
                        }
                        choiceField("距离", value: radiusLabel) {
                            openSheet = .distance
                        }
                    }
                    VStack(spacing: 8) {
                        if canPickFavorites {
                            filterChoice("从我们喜欢的地址中挑选", checked: fromFavorites) {
                                fromFavorites.toggle()
                                keepDrawn(in: drawPool)
                            }
                        }
                        filterChoice("去个陌生的地方约会", checked: skipVisited) {
                            skipVisited.toggle()
                            if skipVisited { showSkipHint = true }
                            keepDrawn(in: drawPool)
                        }
                    }
                    .padding(.top, 2)
                    if !note.isEmpty {
                        Text(note)
                            .font(.system(size: 13))
                            .foregroundStyle(mood.stone)
                    }
                    ZStack {
                        placeCard(drawn, idle: drawn == nil ? "今天去哪儿" : "")
                            .id(drawn?.id)
                            .transition(reduceMotion ? .identity : .asymmetric(
                                insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                removal: .opacity))
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.7), value: drawn?.id)
                    .padding(.top, 8)
                    actions(drawn: drawn, enabled: !pool.isEmpty && !busy)
                }
                // 卡片顺序对齐安卓：对方发来的 → 我发出的 → 已约定
                if !theirPending.isEmpty || !myPending.isEmpty || !upcomingPlans.isEmpty {
                    VStack(spacing: 12) {
                        ForEach(theirPending, id: \.id) { pending in
                            OutingInviteCard(
                                invite: pending,
                                inviterNickname: outingPartner?.nickname ?? "TA",
                                inviterAvatarUrl: outingPartner?.avatarUrl,
                                busy: busy,
                                onAccept: {
                                    Task { await run("要约成功") { try await repository.acceptOuting(id: pending.id) } }
                                },
                                onDecline: {
                                    Task { await run("已告诉对方，这次先不去") { try await repository.declineOuting(id: pending.id) } }
                                }
                            )
                        }
                        ForEach(myPending, id: \.id) { pending in
                            OutingInviteCard(
                                invite: pending,
                                inviterNickname: outingMe?.nickname ?? "TA",
                                inviterAvatarUrl: outingMe?.avatarUrl,
                                busy: busy,
                                onCancel: {
                                    Task { await run("已取消邀请") { try await repository.cancelOuting(id: pending.id) } }
                                }
                            )
                        }
                        ForEach(upcomingPlans) { item in
                            agreedPlanCard(item)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
            .loverReadableWidth()
        }
        .background(mood.background.ignoresSafeArea())
        .sheet(item: $openSheet) { kind in
            choiceSheet(kind)
                .loverAdaptiveSheet()
                .presentationDragIndicator(.visible)
                .presentationBackground(mood.background)
        }
        .onChange(of: openSheet) { _, kind in
            if kind == nil { cityQuery = "" }
        }
        .sheet(item: $clockSheet, onDismiss: { clockDraft.cancel() }) { kind in
            clockPicker(kind)
                .loverAdaptiveSheet()
                .presentationDragIndicator(.visible)
                .presentationBackground(mood.background)
        }
        .alert("去个陌生的地方约会", isPresented: $showSkipHint) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("选中后，会排除已接收过邀请的地方")
        }
        .navigationDestination(isPresented: $showHistory) {
            OutingHistoryView(onMakeUp: { placeId in
                // 补遗憾：关记录页、展开新建面板并预选该地址，可直接邀请 TA（对齐安卓 onMakeUp）
                showHistory = false
                composing = true
                drawnId = placeId
            })
            .toolbar(.hidden, for: .navigationBar)
        }
        .navigationDestination(isPresented: $showFavorites) {
            FavoritePlacesView(onAgain: { placeId in
                // 再去一次：关喜欢页、展开新建面板并预选该地址（对齐安卓 onAgain）
                showFavorites = false
                composing = true
                drawnId = placeId
            })
            .toolbar(.hidden, for: .navigationBar)
        }
        .alert("完成这次约定", isPresented: $showComplete, presenting: completeTarget) { target in
            Button("再想想", role: .cancel) {}
            Button("完成") {
                Task { await run("这次约定已完成") { _ = try await repository.completeOuting(id: target.id) } }
            }
        } message: { target in
            Text("「\(target.placeName)」标记完成后会从待完成里收起，双方都不再看到这条待办。")
        }
        .alert("注意事项", isPresented: $showNote) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(noteText)
        }
        .safeAreaInset(edge: .bottom) {
            if !notice.isEmpty {
                Text(notice)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(mood.softSurface)
            }
        }
        .task { await reload() }
        .task(id: locationIntent) {
            guard let intent = locationIntent else { return }
            let outcome = await OnceLocation().requestStreet()
            guard !Task.isCancelled else { return }
            switch intent {
            case .city: await useCity(outcome)
            case .distance:
                if case .ready(let location) = outcome { here = location.coordinate }
                else { here = nil }
                keepDrawn(in: drawPool)
            }
            if !Task.isCancelled { locationIntent = nil }
        }
        .onDisappear { locationIntent = nil }
        .onChange(of: pool.map(\.id)) { _, ids in
            if let drawnId, !ids.contains(drawnId) { self.drawnId = nil }
        }
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(mood.accent)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text("去哪玩")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(mood.accent.opacity(0.92))
                Text("WHERE NEXT")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.2)
                    .foregroundStyle(mood.stone)
            }
            Spacer()
            HStack(spacing: 8) {
                pageEntry("喜欢") { showFavorites = true }
                pageEntry("记录") { showHistory = true }
            }
        }
        .padding(.top, 8)
    }

    private var cityRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .lastTextBaseline) {
                Button {
                    if !cityChoices.isEmpty { openSheet = .city }
                } label: {
                    HStack(alignment: .lastTextBaseline, spacing: 2) {
                        Text(city)
                            .font(.system(size: 22, weight: .regular, design: .serif))
                            .foregroundStyle(mood.accent)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(mood.soft)
                            .padding(.bottom, 3)
                    }
                }
                .buttonStyle(.plain)
                .disabled(cityChoices.isEmpty)
                if !hereDetail.isEmpty {
                    MarqueeText(text: hereDetail, color: mood.stone)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer(minLength: 8)
                }
                Button("使用当前位置") { locationIntent = .city }
                    .disabled(locationIntent != nil)
                    .font(.system(size: 15))
                    .foregroundStyle(mood.soft)
                    .buttonStyle(.plain)
            }
        }
    }

    private func clockField(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote).foregroundStyle(mood.stone)
            HStack(spacing: 8) {
                Text(value).font(.body).foregroundStyle(mood.ink)
                Spacer(minLength: 0)
                Image(systemName: label == "日期" ? "calendar" : "clock")
                    .foregroundStyle(mood.soft)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(mood.softOutline))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func clockPicker(_ kind: ClockSheet) -> some View {
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .year, value: 2, to: start) ?? start
        return ScrollView {
            VStack(spacing: 8) {
                Text(kind == .date ? "日期" : "时间")
                    .font(.system(size: 22, weight: .medium, design: .serif))
                    .foregroundStyle(mood.accent)
                Text(kind == .date ? OutingClock.fullLabel(clockDraft.value) : OutingClock.timeLabel(clockDraft.value))
                    .font(.system(size: 28, weight: .medium, design: .serif))
                    .foregroundStyle(mood.accent)
                if kind == .date {
                    DatePicker("日期", selection: $clockDraft.value, in: start...end, displayedComponents: .date)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                } else {
                    DatePicker("时间", selection: $clockDraft.value, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                }
                HStack(spacing: 12) {
                    Button { clockSheet = nil } label: {
                        Text("取消").frame(minWidth: 64, minHeight: 48).contentShape(Rectangle())
                    }
                    .foregroundStyle(mood.stone)
                    Button {
                        clockDraft.confirm(into: &meetDate, minDate: start, maxDate: end)
                        clockSheet = nil
                    } label: {
                        Text("确认")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(mood.soft, in: Capsule())
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
            .padding(.top, 16)
            .loverSheetContentHeight()
        }
        .environment(\.locale, Locale(identifier: "zh_CN"))
    }

    private func choiceField(_ label: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(mood.stone)
                Text(value)
                    .font(.system(size: 16))
                    .foregroundStyle(mood.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(mood.softOutline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func choiceSheet(_ kind: FilterKind) -> some View {
        Group {
            if kind == .city {
                cityChoiceSheet
            } else {
                otherChoiceSheet(kind)
            }
        }
    }

    private var cityChoiceSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("选择城市")
                .font(.system(size: 22, weight: .medium, design: .serif))
                .foregroundStyle(mood.accent)
                .padding(.bottom, 12)
            TextField("城市或首字母", text: $cityQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 16))
                .padding(.horizontal, 16)
                .frame(height: 52)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(mood.softOutline, lineWidth: 1)
                }
            if !filteredCities.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(filteredCities, id: \.self) { item in
                            optionRow(item, selected: city == item) {
                                if item != city { hereDetail = "" }
                                city = item
                                if !canPickFavorites { fromFavorites = false }
                                keepDrawn(in: drawPool)
                                openSheet = nil
                            }
                        }
                    }
                }
                .frame(height: min(420, CGFloat(filteredCities.count) * 52))
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 28)
        .loverSheetContentHeight()
    }

    private func otherChoiceSheet(_ kind: FilterKind) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(kind == .category ? "类型" : "距离")
                    .font(.system(size: 22, weight: .medium, design: .serif))
                    .foregroundStyle(mood.accent)
                    .padding(.bottom, 8)
                if kind == .category {
                    optionRow("全部", selected: category.isEmpty) {
                        category = ""
                        keepDrawn(in: drawPool)
                        openSheet = nil
                    }
                    ForEach(categories, id: \.self) { item in
                        optionRow(item, selected: category == item) {
                            category = item
                            keepDrawn(in: drawPool)
                            openSheet = nil
                        }
                    }
                } else {
                    ForEach(["不限", "1 公里", "3 公里", "5 公里", "10 公里"], id: \.self) { label in
                        optionRow(label, selected: radiusLabel == label) {
                            chooseRadius(label)
                            openSheet = nil
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)
            .padding(.bottom, 28)
            .loverSheetContentHeight()
        }
    }

    private func optionRow(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                    .font(.system(size: 17, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? mood.accent : mood.stone)
                Spacer()
                if selected {
                    Circle()
                        .fill(mood.soft)
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var radiusLabel: String {
        switch radiusKm {
        case 1: return "1 公里"
        case 3: return "3 公里"
        case 5: return "5 公里"
        case 10: return "10 公里"
        default: return "不限"
        }
    }

    private var upcomingPlans: [PendingOutingMemory] {
        repository.session.pendingOutingMemories.sorted { lhs, rhs in
            let left = (lhs.meetAt?.isEmpty == false ? lhs.meetAt : nil) ?? lhs.mediaDate
            let right = (rhs.meetAt?.isEmpty == false ? rhs.meetAt : nil) ?? rhs.mediaDate
            return left < right
        }
    }

    /// 按角色拆分的待回应邀约（对齐安卓 myPending/theirPending），列表来自 /api/outings/pending。
    private var myPending: [OutingInviteDTO] {
        repository.session.pendingOutings.filter { $0.role == "initiator" }
    }

    private var theirPending: [OutingInviteDTO] {
        repository.session.pendingOutings.filter { $0.role == "recipient" }
    }

    private var outingMe: User? { repository.session.user }

    private var outingPartner: CoupleMember? {
        repository.session.members.first { $0.id != repository.session.user?.id }
    }

    private var showDraw: Bool {
        // 待回应邀约不再阻塞抽签：无卡或展开新建面板时都可抽（对齐安卓）
        (upcomingPlans.isEmpty && myPending.isEmpty && theirPending.isEmpty) || composing
    }

    private func planPlace(_ item: PendingOutingMemory) -> OutingPlaceDTO {
        let matched = places.first { $0.city == item.city && $0.name == item.placeName }
        return OutingPlaceDTO(
            id: item.placeId.isEmpty ? (matched?.id ?? item.id) : item.placeId,
            city: item.city,
            name: item.placeName,
            blurb: item.blurb.isEmpty ? (matched?.blurb ?? "") : item.blurb,
            note: item.note.isEmpty ? matched?.note : item.note,
            area: item.area.isEmpty ? (matched?.area ?? "") : item.area,
            address: item.address.isEmpty ? (matched?.address ?? "") : item.address,
            category: matched?.category ?? "",
            imageUrl: (item.imageUrl?.isEmpty == false ? item.imageUrl : nil) ?? matched?.imageUrl
        )
    }

    private func planWhen(_ item: PendingOutingMemory) -> String {
        if let label = OutingClock.label(item.meetAt), !label.isEmpty { return label }
        let raw = String(item.mediaDate.prefix(10))
        let parts = raw.split(separator: "-")
        if parts.count == 3, let month = Int(parts[1]), let day = Int(parts[2]), month > 0, day > 0 {
            return "\(month)月\(day)日"
        }
        return item.mediaDate
    }

    private func agreedPlanCard(_ item: PendingOutingMemory) -> some View {
        let place = planPlace(item)
        let whenText = planWhen(item)
        let detail = [whenText, place.area].filter { !$0.isEmpty }.joined(separator: " · ")
        let canComplete = item.mediaItemId.isEmpty
        return ZStack(alignment: .bottomLeading) {
            Color.clear
                .overlay {
                    Image("OutingIdle").resizable().scaledToFill()
                    if let url = place.imageUrl, !url.isEmpty {
                        RemoteImage(urlString: url)
                    }
                }
                .clipped()
            LinearGradient(
                colors: [Color.black.opacity(0.08), Color(hex: 0x4A2A32).opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    // 双人叠放小头像（白环保证照片上的对比度），与「我们」页双圆像同族（对齐安卓）
                    ZStack(alignment: .leading) {
                        InviteAvatar(nickname: outingMe?.nickname ?? "", avatarUrl: outingMe?.avatarUrl)
                        InviteAvatar(nickname: outingPartner?.nickname ?? "", avatarUrl: outingPartner?.avatarUrl)
                            .offset(x: 24)
                    }
                    .frame(width: 56, height: 32, alignment: .leading)
                    Text("约定好了")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.82))
                }
                Text(place.name)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if !detail.isEmpty || canComplete {
                    HStack(spacing: 10) {
                        Text(detail)
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if canComplete {
                            Button {
                                completeTarget = item
                                showComplete = true
                            } label: {
                                Text("完成")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(Color.white.opacity(0.65), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                        }
                    }
                }
                if !place.address.isEmpty {
                    Text(place.address)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.74))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 232)
        .overlay(alignment: .topTrailing) {
            if !(place.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    noteText = place.note ?? ""
                    showNote = true
                } label: {
                    Image(systemName: "info")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color(hex: 0xB84F66))
                        .frame(width: 32, height: 32)
                        .background(Color(hex: 0xFFFCFB).opacity(0.92), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(14)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
    }

    @ViewBuilder
    private func actions(drawn: OutingPlaceDTO?, enabled: Bool) -> some View {
        if drawn == nil {
            roseButton("去哪玩", enabled: enabled) { pickNext() }
        } else {
            HStack(spacing: 10) {
                Button {
                    clockDraft.begin(meetDate)
                    clockSheet = .date
                } label: {
                    clockField("日期", LoverDateField.display(meetDate))
                }
                .buttonStyle(.plain)
                Button {
                    clockDraft.begin(meetDate)
                    clockSheet = .time
                } label: {
                    clockField("时间", OutingClock.timeLabel(meetDate))
                }
                .buttonStyle(.plain)
            }
            Button {
                recordMemory.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: recordMemory ? "checkmark.square.fill" : "square")
                        .foregroundStyle(recordMemory ? mood.soft : mood.stone.opacity(0.45))
                    Text("对方同意后，记一条待完成的时光")
                        .font(.system(size: 13))
                        .foregroundStyle(mood.stone)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)
            roseButton("邀请 TA", enabled: !busy) {
                guard let id = drawn?.id else { return }
                Task {
                    // 邀约发出后收起新建面板，回到列表看新发出的卡（对齐安卓 onInvite）
                    await run("已邀请，等 TA 回应", onDone: {
                        composing = false
                        drawnId = nil
                    }) { try await repository.createOuting(placeId: id, recordMemory: recordMemory, meetAt: OutingClock.iso(meetDate)) }
                }
            }
            Button("换一个") { pickNext() }
                .font(.system(size: 15))
                .foregroundStyle(mood.stone)
                .frame(maxWidth: .infinity, minHeight: 44)
                .disabled(busy)
        }
    }

    private func pageEntry(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(mood.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(mood.softOutline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func filterChoice(_ title: String, checked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Circle()
                    .fill(checked ? mood.soft : mood.softOutline)
                    .frame(width: 8, height: 8)
                Text(title)
                    .font(.system(size: 15))
                    .foregroundStyle(checked ? mood.accent : mood.stone)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(checked ? mood.blush : Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(mood.softOutline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func roseButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(mood.soft.opacity(enabled ? 1 : 0.45), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    @ViewBuilder
    private func placeCard(_ place: OutingPlaceDTO?, idle: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Color(hex: 0x4A2A32))
            if let url = place?.imageUrl, !url.isEmpty {
                Color.clear
                    .overlay {
                        RemoteImage(urlString: url)
                    }
                    .clipped()
            } else {
                // 对齐安卓 PlaceCard：无远程图时用 outing_idle 背景图（ContentScale.Crop）。
                Color.clear
                    .overlay {
                        Image("OutingIdle")
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
            }
            LinearGradient(
                colors: [Color.black.opacity(0.12), Color(hex: 0x4A2A32).opacity(0.46)],
                startPoint: .top,
                endPoint: .bottom
            )
            if let place, !idle.isEmpty || drawnId != nil {
                VStack(spacing: 8) {
                    if !place.category.isEmpty {
                        Text(place.category)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    Text(place.name)
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    if !place.blurb.isEmpty {
                        Text(place.blurb)
                            .font(.system(size: 16))
                            .foregroundStyle(.white.opacity(0.92))
                            .multilineTextAlignment(.center)
                    }
                    if !place.area.isEmpty {
                        Text(place.area)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.78))
                    }
                    if !place.address.isEmpty {
                        Text(place.address)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.72))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    if let distance = distanceText(place), !distance.isEmpty {
                        Text(distance)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.86))
                    }
                }
                .padding(28)
            } else {
                Text(idle.isEmpty ? "今天去哪儿" : idle)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 280)
        .overlay(alignment: .topTrailing) {
            if let place, !(place.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    noteText = place.note ?? ""
                    showNote = true
                } label: {
                    Image(systemName: "info")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color(hex: 0xB84F66))
                        .frame(width: 32, height: 32)
                        .background(Color(hex: 0xFFFCFB).opacity(0.92), in: Circle())
                }
                .buttonStyle(.plain)
                .padding(14)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
    }

    private var canPickFavorites: Bool {
        places.filter { $0.city == city && favoriteIds.contains($0.id) }.count >= 2
    }

    private var pickingFavorites: Bool { fromFavorites && canPickFavorites }

    private var drawPool: [OutingPlaceDTO] {
        places.filter { place in
            if place.city != city { return false }
            if !category.isEmpty && place.category != category { return false }
            if pickingFavorites && !favoriteIds.contains(place.id) { return false }
            if skipVisited && visited.contains(place.id) { return false }
            if let radiusKm {
                guard let here, let latitude = place.latitude, let longitude = place.longitude else { return false }
                return distanceKm(here, latitude, longitude) <= Double(radiusKm)
            }
            return true
        }
    }

    private func filterNote(pool: [OutingPlaceDTO]) -> String {
        guard showDraw else { return "" }
        let inCity = places.filter { $0.city == city }
        let cityFavorites = inCity.filter { favoriteIds.contains($0.id) }
        if pickingFavorites && cityFavorites.isEmpty { return "这座城市还没有我们喜欢的地址" }
        let byCategory = category.isEmpty ? inCity : inCity.filter { $0.category == category }
        if !category.isEmpty && byCategory.isEmpty { return "这一类还没有地点" }
        let byFavorite = pickingFavorites ? byCategory.filter { favoriteIds.contains($0.id) } : byCategory
        if pickingFavorites && byFavorite.isEmpty && !byCategory.isEmpty { return "这一类还没有我们喜欢的地址" }
        let byVisited = skipVisited ? byFavorite.filter { !visited.contains($0.id) } : byFavorite
        if skipVisited && byVisited.isEmpty && !byFavorite.isEmpty { return "去过的都抽过了" }
        // divergence: iOS 可单独关闭“精确位置” — 原因: 50 米距离筛选需要完整精度 — 替代方案: 明确提示精确定位
        if radiusKm != nil && here == nil { return "要按距离抽，需要允许精确定位" }
        let located = byVisited.filter { $0.latitude != nil && $0.longitude != nil }
        if radiusKm != nil && located.isEmpty && !byVisited.isEmpty { return "这些地点还没能定位，暂时不能按距离抽" }
        if radiusKm != nil && pool.isEmpty { return pickingFavorites ? "这个范围内还没有我们喜欢的地址" : "这个范围内还没有地点" }
        return ""
    }

    private func keepDrawn(in pool: [OutingPlaceDTO]) {
        if let drawnId, !pool.contains(where: { $0.id == drawnId }) {
            self.drawnId = nil
        }
    }

    private func pickNext() {
        guard !busy else { return }
        let pool = drawPool
        guard !pool.isEmpty else { return }
        let fresh = pool.filter { !seenIds.contains($0.id) }
        let source = fresh.isEmpty ? pool : fresh
        guard let picked = source.randomElement()?.id else { return }
        drawnId = picked
        seenIds = fresh.isEmpty ? [picked] : seenIds.union([picked])
    }

    private func distanceText(_ place: OutingPlaceDTO) -> String? {
        guard let here, let latitude = place.latitude, let longitude = place.longitude else { return nil }
        let km = distanceKm(here, latitude, longitude)
        let text = km < 10 ? String(format: "%.1f", km) : String(format: "%.0f", km)
        return "约 \(text) 公里"
    }

    private func distanceKm(_ from: CLLocationCoordinate2D, _ latitude: Double, _ longitude: Double) -> Double {
        let earth = 6371.0
        let dLat = (latitude - from.latitude) * .pi / 180
        let dLng = (longitude - from.longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(from.latitude * .pi / 180) * cos(latitude * .pi / 180) * sin(dLng / 2) * sin(dLng / 2)
        return earth * 2 * atan2(sqrt(a), sqrt(1 - a))
    }

    private func reload() async {
        do {
            let page = try await repository.outingPlaces()
            places = page.places
            cities = (try? await repository.outingCities()) ?? []
            keepSelectedCity()
            categories = try await repository.outingCategories()
            visited = Set(try await repository.visitedOutingPlaces())
            if let liked = try? await repository.favoriteOutingPlaces() {
                favoriteIds = Set(liked.map(\.id))
            }
            if !canPickFavorites { fromFavorites = false }
            await repository.refreshOutingState()
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "加载失败"
        }
    }

    private func chooseRadius(_ label: String) {
        let km: Int? = switch label {
        case "1 公里": 1
        case "3 公里": 3
        case "5 公里": 5
        case "10 公里": 10
        default: nil
        }
        radiusKm = km
        locationIntent = km == nil ? nil : .distance
    }

    private func useCity(_ outcome: HereOutcome) async {
        switch outcome {
        case .ready(let location):
            here = location.coordinate
            let described = await resolvedHereAddress(for: location)
            guard !Task.isCancelled else { return }
            hereDetail = described?.detail ?? ""
            let located = described?.city ?? ""
            if let matched = matchCity(located) {
                city = matched
                if !canPickFavorites { fromFavorites = false }
                keepDrawn(in: drawPool)
            } else if !located.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                notice = "\(bareCityName(located))还没有可去的地点"
            } else if hereDetail.isEmpty {
                notice = "当前位置已拿到，地址没有解析出来"
            }
        case .coarse:
            hereDetail = ""
            notice = "当前地理定位有偏差，暂时无法使用"
        case .denied:
            hereDetail = ""
            notice = "需要允许定位，才能使用当前位置"
        case .unavailable:
            hereDetail = ""
            notice = "没有拿到当前位置"
        }
    }

    /// 服务端街道为空或请求失败时，改用系统逆地理，避免定位成功却提示地址解析失败。
    private func resolvedHereAddress(for location: CLLocation) async -> HereAddress? {
        if let remote = try? await repository.describeHere(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        ), hereAddressPresent(remote) {
            return remote
        }
        return await localHereAddress(for: location)
    }

    private func hereAddressPresent(_ address: HereAddress) -> Bool {
        !address.city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !address.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func localHereAddress(for location: CLLocation) async -> HereAddress? {
        let geocoder = CLGeocoder()
        let marks = try? await geocoder.reverseGeocodeLocation(
            location,
            preferredLocale: Locale(identifier: "zh_CN")
        )
        guard let mark = marks?.first else { return nil }
        let city = [mark.locality, mark.administrativeArea]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        var pieces: [String] = []
        for item in [mark.subLocality, mark.thoroughfare, mark.subThoroughfare] {
            let text = item?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty, !pieces.contains(text) { pieces.append(text) }
        }
        var detail = pieces.joined()
        if detail.isEmpty {
            detail = (mark.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        for prefix in [mark.administrativeArea, mark.locality, city, "南京市", "南京"] {
            let text = prefix?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty, detail.hasPrefix(text) {
                detail = String(detail.dropFirst(text.count))
            }
        }
        detail = detail.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        guard !city.isEmpty || !detail.isEmpty else { return nil }
        return HereAddress(city: city, detail: detail)
    }

    private var cityChoices: [String] {
        if !cities.isEmpty { return cities }
        var names: [String] = []
        for place in places where !place.city.isEmpty && !names.contains(place.city) {
            names.append(place.city)
        }
        return names
    }

    private var filteredCities: [String] {
        let query = cityQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return cityChoices }
        return cityChoices.filter { cityMatches($0, query) }
    }

    private func cityMatches(_ city: String, _ rawQuery: String) -> Bool {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return true }
        if city.localizedCaseInsensitiveContains(query) { return true }
        let letters = query.lowercased().filter { $0 >= "a" && $0 <= "z" }
        let compact = query.filter { !$0.isWhitespace }
        guard !letters.isEmpty, letters.count == compact.count else { return false }
        let spelling = latinSpelling(city).lowercased()
        let full = spelling.filter { $0 >= "a" && $0 <= "z" }
        guard !full.isEmpty else { return false }
        var initials = ""
        var atWord = true
        for character in spelling {
            if character >= "a" && character <= "z" {
                if atWord {
                    initials.append(character)
                    atWord = false
                }
            } else {
                atWord = true
            }
        }
        return full.contains(letters) || initials.contains(letters)
    }

    private func latinSpelling(_ text: String) -> String {
        let mutable = NSMutableString(string: text)
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripCombiningMarks, false)
        return mutable as String
    }

    private func keepSelectedCity() {
        let choices = cityChoices
        guard !choices.isEmpty, !choices.contains(city) else { return }
        city = choices[0]
    }

    private func bareCityName(_ name: String) -> String {
        let text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasSuffix("地区"), text.count > 2 { return String(text.dropLast(2)) }
        if text.hasSuffix("市") || text.hasSuffix("州") || text.hasSuffix("盟") { return String(text.dropLast()) }
        return text
    }

    private func matchCity(_ located: String) -> String? {
        let raw = located.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let bare = bareCityName(raw)
        return cityChoices.first { $0 == raw || $0 == bare || raw.hasPrefix($0) || bare.hasPrefix($0) }
    }

    private func run(_ success: String, onDone: (() -> Void)? = nil, _ work: () async throws -> Void) async {
        if busy { return }
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await work()
            notice = success
            // 邀约操作内部已刷新待回应列表与已约定卡（refreshOutingState）
            onDone?()
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "操作失败"
        }
    }
}

/// 「去哪玩」邀约卡（对齐安卓 OutingInviteCard）：
/// recipient+pending 完整卡（可快速接受/拒绝）；initiator+pending 等待变体（可取消）；
/// accepted 成功条（首页短暂停留后收起）。地点图做背景 + 暖暗遮罩，无图回退 blush→peach 渐变软卡。
struct OutingInviteCard: View {
    @Environment(\.mood) private var mood
    var invite: OutingInviteDTO
    var inviterNickname: String
    var inviterAvatarUrl: String?
    var busy = false
    var onAccept: () -> Void = {}
    var onDecline: () -> Void = {}
    var onCancel: () -> Void = {}
    var onOpen: () -> Void = {}
    @State private var breath = false
    @State private var loadedPhotoURL: String?

    var body: some View {
        if invite.status == "accepted" {
            acceptedRow
        } else {
            pendingCard
        }
    }

    private var acceptedRow: some View {
        let detail = [OutingClock.label(invite.meetAt) ?? "", invite.place.name]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return Button(action: onOpen) {
            HStack(spacing: 10) {
                Text("✓")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(mood.soft)
                Text("已约定 · " + detail)
                    .font(.system(size: 15))
                    .foregroundStyle(mood.accent)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(mood.softOutline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var pendingCard: some View {
        let recipient = invite.role == "recipient"
        let trimmed = inviterNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let nickname = trimmed.isEmpty ? "TA" : trimmed
        let onPhoto = invite.place.imageUrl?.isEmpty == false && loadedPhotoURL == invite.place.imageUrl
        let nameColor: Color = onPhoto ? .white : mood.accent
        let nickColor: Color = onPhoto ? Color.white.opacity(0.92) : mood.accent
        let labelColor: Color = onPhoto ? Color.white.opacity(0.7) : mood.stone
        let leadColor: Color = onPhoto ? Color.white.opacity(0.78) : mood.stone
        let metaColor: Color = onPhoto ? Color.white.opacity(0.78) : mood.stone
        let quietColor: Color = onPhoto ? Color.white.opacity(0.85) : mood.stone
        let meta = [invite.place.area, OutingClock.label(invite.meetAt) ?? "", recipient ? "" : "等 TA 回应"]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        return Button(action: onOpen) {
            ZStack(alignment: .topLeading) {
                LinearGradient(
                    colors: [mood.blush, mood.peach.opacity(0.55)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Color.clear
                    .overlay {
                        RemoteImage(urlString: invite.place.imageUrl, onLoad: { loaded in
                            loadedPhotoURL = loaded ? invite.place.imageUrl : nil
                        })
                    }
                    .clipped()
                if onPhoto {
                    LinearGradient(
                        colors: [Color.black.opacity(0.22), Color(hex: 0x4A2A32).opacity(0.55)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                } else {
                    Image("LoverLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .rotationEffect(.degrees(12))
                        .opacity(0.14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(10)
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        InviteAvatar(nickname: nickname, avatarUrl: inviterAvatarUrl)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(nickname)
                                .font(.system(size: 15))
                                .foregroundStyle(nickColor)
                                .lineLimit(1)
                            Text(recipient ? "OUTING INVITE · 去哪玩邀约" : "OUTING INVITE · 已邀请")
                                .font(.system(size: 10, weight: .medium))
                                .tracking(1.2)
                                .foregroundStyle(labelColor)
                        }
                        Spacer(minLength: 0)
                    }
                    Spacer().frame(height: 10)
                    Text(recipient ? "我们一起去" : "已邀请 TA 去")
                        .font(.system(size: 15))
                        .foregroundStyle(leadColor)
                    Text(recipient ? "\(invite.place.name) 玩呀" : invite.place.name)
                        .font(.system(size: 22, weight: .medium, design: .serif))
                        .foregroundStyle(nameColor)
                        .lineLimit(2)
                    Spacer().frame(height: 4)
                    HStack(spacing: 4) {
                        Image(systemName: "mappin")
                            .font(.system(size: 10))
                            .foregroundStyle(metaColor)
                        Text(meta)
                            .font(.system(size: 13))
                            .foregroundStyle(metaColor)
                            .lineLimit(1)
                    }
                    if !invite.place.address.isEmpty {
                        Spacer().frame(height: 4)
                        Text(invite.place.address)
                            .font(.system(size: 10))
                            .foregroundStyle(metaColor)
                            .lineLimit(2)
                    }
                    Spacer().frame(height: 14)
                    if recipient {
                        HStack(spacing: 12) {
                            Button(action: onAccept) {
                                Text("好呀，一起去")
                                    .font(.system(size: 15))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(mood.soft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                            .scaleEffect(!busy && breath ? 1.03 : 1)
                            Button("下次再说", action: onDecline)
                                .font(.system(size: 15))
                                .foregroundStyle(quietColor)
                                .buttonStyle(.plain)
                                .disabled(busy)
                        }
                    } else {
                        Button("取消邀请", action: onCancel)
                            .font(.system(size: 15))
                            .foregroundStyle(quietColor)
                            .frame(maxWidth: .infinity)
                            .buttonStyle(.plain)
                            .disabled(busy)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .onAppear {
            // recipient 接受按钮呼吸动画（对齐安卓 breath 1→1.03 / 1.4s）
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                breath = true
            }
        }
    }
}

/// 邀约卡头像：白环 + 圆形头像/首字占位（对齐安卓 InviteAvatar 32dp）。
private struct InviteAvatar: View {
    @Environment(\.mood) private var mood
    var nickname: String
    var avatarUrl: String?

    var body: some View {
        ZStack {
            Circle().fill(mood.soft.opacity(0.9))
            if let avatarUrl, !avatarUrl.isEmpty {
                RemoteImage(urlString: avatarUrl).scaledToFill()
            } else {
                Text(nickname.prefix(1).description)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 28, height: 28)
        .clipShape(Circle())
        .padding(2)
        .background(.white, in: Circle())
    }
}

private extension CurrentOutingPage {
    var takeIfPending: OutingInviteDTO? {
        guard let invite, invite.status == "pending" else { return nil }
        return invite
    }
}

private struct MarqueeText: View {
    let text: String
    let color: Color
    var fontSize: CGFloat = 10
    var weight: Font.Weight = .regular
    @State private var shift: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let textWidth = measuredWidth()
            let travel = max(0, textWidth - geo.size.width)
            Text(text)
                .font(.system(size: fontSize, weight: weight))
                .foregroundStyle(color)
                .lineLimit(1)
                .fixedSize()
                .offset(x: -shift)
                .onAppear { run(travel: travel) }
                .onChange(of: text) { _, _ in
                    shift = 0
                    run(travel: travel)
                }
        }
        .frame(height: fontSize + 4)
        .clipped()
    }

    private func measuredWidth() -> CGFloat {
        let uiWeight: UIFont.Weight = weight == .semibold ? .semibold : (weight == .medium ? .medium : .regular)
        let font = UIFont.systemFont(ofSize: fontSize, weight: uiWeight)
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func run(travel: CGFloat) {
        guard travel > 4 else { return }
        withAnimation(.linear(duration: Double(travel) / 24).delay(0.6).repeatForever(autoreverses: true)) {
            shift = travel
        }
    }
}

private enum HereOutcome {
    case ready(CLLocation)
    case coarse
    case denied
    case unavailable
}

@MainActor
private final class OnceLocation: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<HereOutcome, Never>?
    private var coarse: CLLocation?
    private var deadline: Task<Void, Never>?
    private var updating = false

    func requestStreet() async -> HereOutcome {
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return .denied }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                guard !Task.isCancelled else { finish(.unavailable); return }
                deadline = Task {
                    do { try await Task.sleep(for: .seconds(12)) } catch { return }
                    finish(outcome(recentLocation()))
                }
                manager.delegate = self
                if status == .notDetermined {
                    manager.requestWhenInUseAuthorization()
                } else {
                    start()
                }
            }
        } onCancel: {
            Task { @MainActor in self.finish(.unavailable) }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            start()
        case .denied, .restricted:
            finish(.denied)
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, coordinatePresent(location), location.horizontalAccuracy >= 0 else { return }
        if location.horizontalAccuracy <= 50 {
            finish(.ready(location))
            return
        }
        if location.horizontalAccuracy < (coarse?.horizontalAccuracy ?? .infinity) {
            coarse = location
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(outcome(recentLocation()))
    }

    private func precise(_ location: CLLocation?) -> CLLocation? {
        guard let location, location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 50 else { return nil }
        guard location.coordinate.latitude != 0 || location.coordinate.longitude != 0 else { return nil }
        return location
    }

    private func coordinatePresent(_ location: CLLocation) -> Bool {
        location.coordinate.latitude != 0 || location.coordinate.longitude != 0
    }

    private func recentLocation() -> CLLocation? {
        guard let location = precise(manager.location) else { return nil }
        let age = Date().timeIntervalSince(location.timestamp)
        guard age >= 0, age < 120 else { return nil }
        return location
    }

    private func recentCoarse() -> CLLocation? {
        guard let location = manager.location, coordinatePresent(location), location.horizontalAccuracy > 50 else { return nil }
        let age = Date().timeIntervalSince(location.timestamp)
        guard age >= 0, age < 120 else { return nil }
        return location
    }

    private func outcome(_ location: CLLocation?) -> HereOutcome {
        if let location { return .ready(location) }
        if coarse != nil || recentCoarse() != nil { return .coarse }
        return .unavailable
    }

    private func start() {
        guard continuation != nil, !updating else { return }
        if let cached = recentLocation() {
            finish(.ready(cached))
            return
        }
        updating = true
        manager.startUpdatingLocation()
    }

    private func finish(_ outcome: HereOutcome) {
        guard let pending = continuation else { return }
        continuation = nil
        deadline?.cancel()
        deadline = nil
        manager.delegate = nil
        manager.stopUpdatingLocation()
        pending.resume(returning: outcome)
    }
}

private struct FavoritePlacesView: View {
    @Environment(\.mood) private var mood
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository
    /// 再去一次回调：关喜欢页、回主页面展开新建面板并预选该地址（对齐安卓 onAgain）。
    var onAgain: (String) -> Void = { _ in }
    @State private var items: [OutingPlaceDTO] = []
    @State private var ready = false
    @State private var failed = false
    @State private var busy = false
    @State private var notice = ""
    @State private var dropTarget: OutingPlaceDTO?
    @State private var showDrop = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(mood.accent)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 2) {
                    Text("我们喜欢的地址")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(mood.accent.opacity(0.92))
                    Text("这一对关系一起收下的地方")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(mood.stone)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            if !ready {
                Spacer()
            } else if failed {
                Text("喜欢的地址暂时没加载出来")
                    .font(.system(size: 15))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                Spacer()
            } else if items.isEmpty {
                VStack(spacing: 12) {
                    Image("LoverLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .rotationEffect(.degrees(12))
                        .opacity(0.14)
                    Text("还没有我们喜欢的地址")
                        .font(.system(size: 15))
                        .foregroundStyle(mood.stone)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(items) { place in
                            FavoritePlaceCardView(
                                place: place,
                                busy: busy,
                                onDrop: { dropTarget = place; showDrop = true },
                                onAgain: { onAgain(place.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .loverReadableWidth()
        .background(mood.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if !notice.isEmpty {
                Text(notice)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(mood.softSurface)
            }
        }
        .task { await reload() }
        .alert("取消喜欢这个地址？", isPresented: $showDrop, presenting: dropTarget) { target in
            Button("先留着", role: .cancel) {}
            Button("取消喜欢") {
                Task { await drop(target) }
            }
        } message: { _ in
            Text("取消后它会从我们喜欢的地址里移除，不影响已有的邀约记录。")
        }
    }

    private func reload() async {
        do {
            items = try await repository.favoriteOutingPlaces()
            failed = false
        } catch {
            failed = true
        }
        ready = true
    }

    private func drop(_ place: OutingPlaceDTO) async {
        guard !busy else { return }
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await repository.unfavoriteOutingPlace(placeId: place.id)
            notice = "已移出我们喜欢的地址"
            await reload()
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "操作失败"
        }
    }
}

/// 喜欢页照片卡——对齐安卓 FavoritePlaceCard：照片背景 + 暖暗渐变遮罩 + 白字，
/// 名称跑马灯、“喜欢”胶囊、area/address/city 元信息、取消喜欢 / 再去一次。
private struct FavoritePlaceCardView: View {
    @Environment(\.mood) private var mood
    let place: OutingPlaceDTO
    let busy: Bool
    var onDrop: () -> Void
    var onAgain: () -> Void
    @State private var photo: UIImage?

    private var hasPhoto: Bool {
        !(place.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
    }
    private var onPhoto: Bool { hasPhoto && photo != nil }

    var body: some View {
        let nameColor = onPhoto ? Color.white : mood.accent
        let actionColor = onPhoto ? Color.white.opacity(0.78) : mood.stone
        let metaColor = onPhoto ? Color.white.opacity(0.7) : mood.stone
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                MarqueeText(text: place.name, color: nameColor, fontSize: 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("喜欢")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        onPhoto ? Color.white.opacity(0.22) : mood.soft,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
            }
            if !place.area.isEmpty {
                Text(place.area)
                    .font(.system(size: 13))
                    .foregroundStyle(metaColor)
                    .padding(.top, 4)
            }
            if !place.address.isEmpty {
                Text(place.address)
                    .font(.system(size: 11))
                    .foregroundStyle(metaColor)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
            HStack(spacing: 0) {
                Text(place.city)
                    .font(.system(size: 11))
                    .foregroundStyle(metaColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onDrop) {
                    Text("取消喜欢").frame(minHeight: 44).contentShape(Rectangle())
                }
                .font(.system(size: 14))
                .foregroundStyle(actionColor)
                .disabled(busy)
                .padding(.horizontal, 8)
                Button(action: onAgain) {
                    Text("再去一次").frame(minHeight: 44).contentShape(Rectangle())
                }
                .font(.system(size: 14))
                .foregroundStyle(onPhoto ? Color.white : mood.accent)
                .disabled(busy)
                .padding(.horizontal, 8)
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background {
            ZStack {
                Color.white
                if hasPhoto, let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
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
        .task(id: place.imageUrl) {
            guard hasPhoto else { photo = nil; return }
            photo = await SignedImageCache.shared.load(urlString: place.imageUrl, cacheKey: "outing-favorite-\(place.id)")
        }
    }
}

private struct OutingHistoryView: View {
    @Environment(\.mood) private var mood
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository
    /// 补遗憾回调：关记录页、回主页面展开新建面板并预选该地址（对齐安卓 onMakeUp）。
    var onMakeUp: (String) -> Void = { _ in }
    @State private var items: [OutingHistoryItem] = []
    @State private var ready = false
    @State private var failed = false
    @State private var filter = "all"
    @State private var busy = false
    @State private var notice = ""
    @State private var cancelTarget: OutingHistoryItem?
    @State private var showCancel = false
    @State private var favoriteIds: Set<String> = []
    @State private var unfavTarget: OutingHistoryItem?
    @State private var showUnfavorite = false
    @State private var detailItem: MediaItem?
    @State private var makeup: PendingOutingMemory?

    /// 保留 pending/accepted/cancelled（对齐安卓 kept，declined 不展示）。
    private var kept: [OutingHistoryItem] {
        items.filter { $0.status == "pending" || $0.status == "accepted" || $0.status == "cancelled" }
    }

    private var shown: [OutingHistoryItem] {
        kept.filter { item in
            switch filter {
            case "mine": return item.role == "initiator"
            case "theirs": return item.role == "recipient"
            case "missed": return item.status == "cancelled"
            default: return true
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(mood.accent)
                        .frame(width: 48, height: 48)
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 2) {
                    Text("邀请记录")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(mood.accent.opacity(0.92))
                    Text("等对方回应、已经答应，和答应后取消的，会留在这里")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(mood.stone)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip("all", "全部")
                    filterChip("mine", "我发起的")
                    filterChip("theirs", "我被邀请的")
                    filterChip("missed", "遗憾未成行")
                }
                .padding(.horizontal, 16)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            if !ready {
                Spacer()
            } else if failed {
                Text("记录暂时没加载出来")
                    .font(.subheadline)
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                Spacer()
            } else if shown.isEmpty {
                VStack(spacing: 12) {
                    Image("LoverLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .rotationEffect(.degrees(12))
                        .opacity(0.14)
                    Text(kept.isEmpty ? "还没有邀约记录" : "这个筛选下还没有记录")
                        .font(.subheadline)
                        .foregroundStyle(mood.stone)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 48)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(shown) { item in
                            OutingHistoryCardView(
                                item: item,
                                busy: busy,
                                onCancel: { cancelTarget = item; showCancel = true },
                                onMakeUp: { onMakeUp(item.placeId) },
                                isOpenable: isCompleted(item),
                                onOpen: { openHistoryItem(item) },
                                favorited: favoriteIds.contains(item.placeId),
                                onToggleFavorite: { toggleFavorite(item) }
                            )
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .loverReadableWidth()
        .background(mood.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if !notice.isEmpty {
                Text(notice)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(mood.softSurface)
            }
        }
        .task { await loadHistory() }
        .alert("取消这次邀约？", isPresented: $showCancel, presenting: cancelTarget) { target in
            Button("再想想", role: .cancel) {}
            Button("取消邀约") {
                Task { await cancel(target) }
            }
        } message: { target in
            Text(target.status == "pending"
                 ? "取消后会通知对方，这条邀约不再等待回应。"
                 : "取消后会通知对方，这次邀约的时光草稿也会一并删除。")
        }
        .alert("取消喜欢这个地址？", isPresented: $showUnfavorite, presenting: unfavTarget) { target in
            Button("先留着", role: .cancel) {}
            Button("取消喜欢") {
                Task { await dropFavorite(target.placeId) }
            }
        } message: { _ in
            Text("取消后它会从我们喜欢的地址里移除，不影响已有的邀约记录。")
        }
        .navigationDestination(isPresented: Binding(get: { detailItem != nil }, set: { if !$0 { detailItem = nil } })) {
            if let detailItem { MediaDetailSheet(item: detailItem).toolbar(.hidden, for: .navigationBar) }
        }
        .onChange(of: detailItem == nil) { _, closed in
            if closed { Task { await loadHistory() } }
        }
        .fullScreenCover(item: $makeup, onDismiss: { Task { await loadHistory() } }) { item in
            MemoryComposeSheet(memory: item)
        }
    }

    private func filterChip(_ key: String, _ label: String) -> some View {
        let selected = filter == key
        return Button { filter = key } label: {
            Text(label)
                .font(.system(size: 13, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : mood.stone)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    selected ? mood.soft : mood.softSurface,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(LoverPressStyle())
    }

    private func isCompleted(_ item: OutingHistoryItem) -> Bool {
        item.status == "accepted" && !(item.completedAt ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func loadHistory() async {
        do {
            items = try await repository.outingHistory()
            failed = false
        } catch {
            failed = true
        }
        // 收藏集合失败静默保留旧值（对齐安卓 refreshFavorites 的 runCatching）。
        if let places = try? await repository.favoriteOutingPlaces() {
            favoriteIds = Set(places.map(\.id))
        }
        ready = true
    }

    /// 收藏心形：未收藏直接收进；已收藏先弹确认（对齐安卓 onToggleFavorite）。
    private func toggleFavorite(_ item: OutingHistoryItem) {
        guard !busy else { return }
        if favoriteIds.contains(item.placeId) {
            unfavTarget = item
            showUnfavorite = true
        } else {
            Task { await keepFavorite(item.placeId) }
        }
    }

    private func keepFavorite(_ placeId: String) async {
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await repository.favoriteOutingPlace(placeId: placeId)
            favoriteIds.insert(placeId)
            notice = "已收进我们喜欢的地址"
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "操作失败"
        }
    }

    private func dropFavorite(_ placeId: String) async {
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await repository.unfavoriteOutingPlace(placeId: placeId)
            favoriteIds.remove(placeId)
            notice = "已移出我们喜欢的地址"
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "操作失败"
        }
    }

    /// 整卡点击：已完成且有时光→详情；已完成无时光→幂等补记草稿后打开补记页（对齐安卓 onOpen）。
    private func openHistoryItem(_ item: OutingHistoryItem) {
        guard isCompleted(item), !busy else { return }
        Task {
            busy = true
            notice = ""
            defer { busy = false }
            do {
                if item.mediaItemId.isEmpty {
                    makeup = try await repository.makeupOutingMemory(id: item.id)
                } else {
                    detailItem = try await repository.mediaDetail(id: item.mediaItemId)
                }
            } catch {
                notice = (error as? LocalizedError)?.errorDescription ?? "打开失败"
            }
        }
    }

    private func cancel(_ item: OutingHistoryItem) async {
        guard !busy else { return }
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await repository.abandonOuting(id: item.id)
            notice = "已取消这次邀约"
            await loadHistory()
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "操作失败"
        }
    }
}

/// 邀请记录卡——对齐安卓 OutingHistoryCard：照片背景 + 暖暗渐变遮罩 + 白字，
/// 状态胶囊、尾行操作（取消邀约/补遗憾/查看或补记时光/收藏心形）、整卡可点击。
private struct OutingHistoryCardView: View {
    @Environment(\.mood) private var mood
    let item: OutingHistoryItem
    let busy: Bool
    var onCancel: () -> Void
    var onMakeUp: () -> Void
    var isOpenable: Bool = false
    var onOpen: () -> Void = {}
    var favorited: Bool = false
    var onToggleFavorite: () -> Void = {}
    @State private var photo: UIImage?

    private var hasPhoto: Bool {
        !(item.imageUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
    }
    private var onPhoto: Bool { hasPhoto && photo != nil }
    private var completed: Bool {
        item.status == "accepted" && !(item.completedAt ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var canCancel: Bool {
        (item.status == "accepted" && (item.completedAt ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ||
            (item.status == "pending" && item.role == "initiator")
    }

    var body: some View {
        let nameColor = onPhoto ? Color.white : mood.accent
        let actionColor = onPhoto ? Color.white.opacity(0.78) : mood.stone
        let metaColor = onPhoto ? Color.white.opacity(0.7) : mood.stone
        let meetColor = onPhoto ? Color.white.opacity(0.9) : mood.accent
        let chip = chipColors()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                // 地点名过长时跑马灯循环滚动（对齐安卓 basicMarquee）
                MarqueeText(text: item.placeName, color: nameColor, fontSize: 22, weight: .regular)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(outingStatusLine(role: item.role, status: item.status, completedAt: item.completedAt))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(chip.1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(chip.0, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !item.area.isEmpty {
                Text(item.area)
                    .font(.system(size: 13))
                    .foregroundStyle(metaColor)
                    .padding(.top, 4)
            }
            if !item.address.isEmpty {
                Text(item.address)
                    .font(.system(size: 11))
                    .foregroundStyle(metaColor)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
            if let meet = OutingClock.label(item.meetAt) {
                Text("见面 \(meet)")
                    .font(.system(size: 15))
                    .foregroundStyle(meetColor)
                    .padding(.top, 8)
            }
            HStack(spacing: 0) {
                Text(OutingClock.label(item.createdAt).map { "发起于 \($0)" } ?? "")
                    .font(.system(size: 11))
                    .foregroundStyle(metaColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if canCancel {
                    Button(action: onCancel) {
                        Text("取消邀约").frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(actionColor)
                    .disabled(busy)
                    .padding(.horizontal, 8)
                }
                if item.status == "cancelled" {
                    Button(action: onMakeUp) {
                        Text("我们去把遗憾补上吧").frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(onPhoto ? Color.white : mood.accent)
                    .disabled(busy)
                    .padding(.horizontal, 8)
                }
                if completed {
                    Text(item.mediaItemId.isEmpty ? "补记时光 ›" : "查看时光 ›")
                        .font(.system(size: 11))
                        .foregroundStyle(actionColor)
                        .padding(.trailing, 4)
                }
                if completed && !item.placeId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(action: onToggleFavorite) {
                        Image(systemName: favorited ? "heart.fill" : "heart")
                            .font(.system(size: 20))
                            .foregroundStyle(favorited ? (onPhoto ? Color.white : mood.soft) : actionColor)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(LoverPressStyle())
                    .disabled(busy)
                    .accessibilityLabel(favorited ? "取消喜欢" : "收进喜欢")
                }
            }
            .padding(.top, 4)
            if item.status == "cancelled", let resolved = OutingClock.label(item.resolvedAt) {
                Text("取消于 \(resolved)")
                    .font(.system(size: 11))
                    .foregroundStyle(metaColor)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background {
            ZStack {
                Color.white
                if hasPhoto, let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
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
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture {
            if isOpenable, !busy { onOpen() }
        }
        .task(id: item.imageUrl) {
            guard hasPhoto else { photo = nil; return }
            photo = await SignedImageCache.shared.load(urlString: item.imageUrl, cacheKey: "outing-history-\(item.id)")
        }
    }

    private func chipColors() -> (Color, Color) {
        switch item.status {
        case "accepted":
            return (mood.soft, Color.white)
        case "pending":
            return (onPhoto ? Color.white.opacity(0.22) : mood.blush, onPhoto ? Color.white : mood.accent)
        default:
            return (onPhoto ? Color.black.opacity(0.28) : Color(hex: 0xEDE7E4), onPhoto ? Color.white.opacity(0.85) : mood.stone)
        }
    }
}

private func outingStatusLine(role: String, status: String, completedAt: String?) -> String {
    switch status {
    case "pending": return role == "initiator" ? "等对方回应" : "等你回应"
    case "accepted":
        if let completedAt, !completedAt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "已完成" }
        return role == "initiator" ? "对方答应了" : "你答应了"
    case "declined": return role == "initiator" ? "对方下次再说" : "你说了下次再说"
    case "cancelled": return "很遗憾，我们这次没有成行"
    default: return ""
    }
}
