import CoreLocation
import SwiftUI
import UIKit

// divergence: iOS 时光页仍是占位，这里不做「完成这次时光」的选图。
// 邀请勾选仍走同一接口：对方同意后由服务端决定是否创建待完成时光。
// 浮球固定在空间页右下角，安卓可以拖动 — 原因: 空间页还没有安卓那块可拖拽画布。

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
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository

    @State private var places: [OutingPlaceDTO] = []
    @State private var categories: [String] = []
    @State private var visited: Set<String> = []
    @State private var favoriteIds: Set<String> = []
    @State private var fromFavorites = false
    @State private var invite: OutingInviteDTO?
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
    private let locator = OnceLocation()

    var body: some View {
        let pool = drawPool
        let note = filterNote(pool: pool)
        let drawn = pool.first { $0.id == drawnId } ?? places.first { $0.id == drawnId }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                cityRow
                if invite == nil && !upcomingPlans.isEmpty {
                    ForEach(upcomingPlans) { item in
                        agreedPlanCard(item)
                    }
                    Button(composing ? "收起" : "新建要约") {
                        composing.toggle()
                    }
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(mood.accent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(mood.softOutline, lineWidth: 1)
                    )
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
                }
                if invite != nil || showDraw {
                    placeCard(drawn ?? invite?.place, idle: invite == nil && drawn == nil ? "今天去哪儿" : "")
                        .padding(.top, invite == nil ? 8 : 0)
                    if let whenText = OutingClock.label(invite?.meetAt) {
                        Text(whenText)
                            .font(.system(size: 22, weight: .medium, design: .serif))
                            .foregroundStyle(mood.accent)
                            .frame(maxWidth: .infinity)
                    }
                    actions(drawn: drawn, enabled: !pool.isEmpty && !busy)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .background(mood.background.ignoresSafeArea())
        .sheet(item: $openSheet) { kind in
            choiceSheet(kind)
                .presentationDetents(kind == .city ? [.fraction(0.62)] : kind == .distance ? [.medium] : [.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(mood.background)
        }
        .onChange(of: openSheet) { _, kind in
            if kind == nil { cityQuery = "" }
        }
        .sheet(item: $clockSheet) { kind in
            clockPicker(kind)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(mood.background)
        }
        .alert("去个陌生的地方约会", isPresented: $showSkipHint) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("选中后，会排除已接收过邀请的地方")
        }
        .sheet(isPresented: $showHistory) {
            OutingHistoryView(onMakeUp: { placeId in
                // 补遗憾：关记录页、展开新建面板并预选该地址，可直接邀请 TA（对齐安卓 onMakeUp）
                showHistory = false
                composing = true
                drawnId = placeId
            })
                .presentationBackground(mood.background)
        }
        .sheet(isPresented: $showFavorites) {
            FavoritePlacesView()
                .presentationBackground(mood.background)
        }
        .alert("完成这次约定", isPresented: $showComplete, presenting: completeTarget) { target in
            Button("再想想", role: .cancel) {}
            Button("完成") {
                Task { await run("这次约定已完成") { _ = try await repository.completeOuting(id: target.id) } }
            }
        } message: { target in
            Text("「\(target.placeName)」标记完成后会从待完成里收起，双方都不再看到这条待办。")
        }
        .task { await reload() }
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
                    .frame(width: 36, height: 36)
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
                            .font(.system(size: 12, weight: .semibold))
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
                Button("使用当前位置") { Task { await useCity() } }
                    .font(.system(size: 15))
                    .foregroundStyle(mood.soft)
                    .buttonStyle(.plain)
            }
        }
    }

    private func clockField(_ label: String, _ value: String) -> some View {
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

    private func clockPicker(_ kind: ClockSheet) -> some View {
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .year, value: 2, to: start) ?? start
        return VStack(spacing: 8) {
            Text(kind == .date ? "日期" : "时间")
                .font(.system(size: 22, weight: .medium, design: .serif))
                .foregroundStyle(mood.accent)
            Text(kind == .date ? OutingClock.fullLabel(meetDate) : OutingClock.timeLabel(meetDate))
                .font(.system(size: 28, weight: .medium, design: .serif))
                .foregroundStyle(mood.accent)
            if kind == .date {
                DatePicker("日期", selection: $meetDate, in: start...end, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
            } else {
                DatePicker("时间", selection: $meetDate, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
            }
            Button { clockSheet = nil } label: {
                Text("确认")
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(mood.soft, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 24)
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
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                            Task { await chooseRadius(label) }
                            openSheet = nil
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 28)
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

    private var showDraw: Bool {
        invite == nil && (upcomingPlans.isEmpty || composing)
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
            Color(hex: 0x4A2A32)
            if let url = place.imageUrl, !url.isEmpty {
                RemoteImage(urlString: url)
            }
            LinearGradient(
                colors: [Color.black.opacity(0.08), Color(hex: 0x4A2A32).opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 6) {
                Text("约定好了")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.82))
                Text(place.name)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if !detail.isEmpty || canComplete {
                    HStack(spacing: 10) {
                        Text(detail)
                            .font(.system(size: 16))
                            .foregroundStyle(.white.opacity(0.9))
                            .lineLimit(1)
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
        if showDraw {
            if drawn == nil {
            roseButton("去哪玩", enabled: enabled) { pickNext() }
            } else {
                HStack(spacing: 10) {
                    Button { clockSheet = .date } label: {
                        clockField("日期", OutingClock.dayLabel(meetDate))
                    }
                    .buttonStyle(.plain)
                    Button { clockSheet = .time } label: {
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
                    Task { await run("已邀请，等 TA 回应") { try await repository.createOuting(placeId: id, recordMemory: recordMemory, meetAt: OutingClock.iso(meetDate)) } }
                }
                Button("换一个") { pickNext() }
                    .font(.system(size: 15))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
            }
        } else if invite?.role == "recipient" {
            Text("你的另一半随机了一个地方，我们一起去 \(invite?.place.name ?? "") 玩呀")
                .font(.system(size: 17))
                .foregroundStyle(mood.accent)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            roseButton("没问题", enabled: !busy) {
                guard let id = invite?.id else { return }
                Task { await run("要约成功") { try await repository.acceptOuting(id: id) } }
            }
            Button("下次再说") {
                guard let id = invite?.id else { return }
                Task { await run("已告诉对方，这次先不去") { try await repository.declineOuting(id: id) } }
            }
            .font(.system(size: 15))
            .foregroundStyle(mood.stone)
            .frame(maxWidth: .infinity)
        } else {
            Text("已邀请，等 TA 回应")
                .font(.system(size: 15))
                .foregroundStyle(mood.stone)
                .frame(maxWidth: .infinity)
            Button("取消邀请") {
                guard let id = invite?.id else { return }
                Task { await run("已取消邀请") { try await repository.cancelOuting(id: id) } }
            }
            .font(.system(size: 15))
            .foregroundStyle(mood.stone)
            .frame(maxWidth: .infinity)
        }
        if !notice.isEmpty {
            Text(notice)
                .font(.system(size: 13))
                .foregroundStyle(mood.stone)
                .frame(maxWidth: .infinity)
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
                RemoteImage(urlString: url)
            }
            LinearGradient(
                colors: [Color.black.opacity(0.12), Color(hex: 0x4A2A32).opacity(0.46)],
                startPoint: .top,
                endPoint: .bottom
            )
            if let place, !idle.isEmpty || invite != nil || drawnId != nil {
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
        .alert("注意事项", isPresented: $showNote) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(noteText)
        }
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
        guard invite == nil else { return "" }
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
            let current = try await repository.currentOuting()
            invite = current?.status == "pending" || current?.status == "accepted" ? current : nil
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "加载失败"
        }
    }

    private func chooseRadius(_ label: String) async {
        let km: Int? = switch label {
        case "1 公里": 1
        case "3 公里": 3
        case "5 公里": 5
        case "10 公里": 10
        default: nil
        }
        radiusKm = km
        guard km != nil else { return }
        here = await locator.request()?.coordinate
        keepDrawn(in: drawPool)
    }

    private func useCity() async {
        switch await locator.requestStreet() {
        case .ready(let location):
            here = location.coordinate
            let described = try? await repository.describeHere(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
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

    private func run(_ success: String, _ work: () async throws -> Void) async {
        if busy { return }
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await work()
            notice = success
            let current = try await repository.currentOuting()
            invite = current?.status == "pending" || current?.status == "accepted" ? current : nil
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "操作失败"
        }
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
    @State private var shift: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let textWidth = measuredWidth()
            let travel = max(0, textWidth - geo.size.width)
            Text(text)
                .font(.system(size: 10))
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
        .frame(height: 14)
        .clipped()
    }

    private func measuredWidth() -> CGFloat {
        let font = UIFont.systemFont(ofSize: 10)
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

private final class OnceLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<HereOutcome, Never>?
    private var best: CLLocation?
    private var coarse: CLLocation?
    private var finished = false

    func request() async -> CLLocation? {
        if case .ready(let location) = await requestStreet() {
            return location
        }
        return nil
    }

    func requestStreet() async -> HereOutcome {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return .denied }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            self.best = nil
            self.coarse = nil
            self.finished = false
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                start()
            }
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
            if best == nil || location.horizontalAccuracy < best!.horizontalAccuracy {
                best = location
            }
            finish(.ready(location))
            return
        }
        if coarse == nil || location.horizontalAccuracy < coarse!.horizontalAccuracy {
            coarse = location
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(outcome(precise(best) ?? recentLocation()))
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
        guard continuation != nil else { return }
        if let cached = recentLocation() {
            finish(.ready(cached))
            return
        }
        manager.startUpdatingLocation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self else { return }
            self.finish(self.outcome(self.precise(self.best) ?? self.recentLocation()))
        }
    }

    private func finish(_ outcome: HereOutcome) {
        guard !finished else { return }
        finished = true
        manager.stopUpdatingLocation()
        continuation?.resume(returning: outcome)
        continuation = nil
    }
}

private struct FavoritePlacesView: View {
    @Environment(\.mood) private var mood
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository
    @State private var items: [OutingPlaceDTO] = []
    @State private var ready = false
    @State private var failed = false

    var body: some View {
        let cities = Array(Set(items.map(\.city))).sorted()
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(mood.accent)
                        .frame(width: 36, height: 36)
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
                Text("还没有我们喜欢的地址")
                    .font(.system(size: 15))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(cities, id: \.self) { city in
                            Text(city)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(mood.accent)
                                .padding(.top, 8)
                            ForEach(items.filter { $0.city == city }) { place in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(place.name)
                                        .font(.system(size: 17))
                                        .foregroundStyle(mood.accent)
                                    let line = [place.area, place.address].filter { !$0.isEmpty }.joined(separator: " · ")
                                    if !line.isEmpty {
                                        Text(line)
                                            .font(.system(size: 13))
                                            .foregroundStyle(mood.stone)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(mood.background.ignoresSafeArea())
        .task {
            do {
                items = try await repository.favoriteOutingPlaces()
            } catch {
                failed = true
            }
            ready = true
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
                        .frame(width: 36, height: 36)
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
            .frame(height: 40)
            .padding(.top, 12)
            if !ready {
                Spacer()
            } else if failed {
                Text("记录暂时没加载出来")
                    .font(.system(size: 15))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if shown.isEmpty {
                VStack(spacing: 12) {
                    Image("LoverLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 64, height: 64)
                        .rotationEffect(.degrees(12))
                        .opacity(0.14)
                    Text(kept.isEmpty ? "还没有邀约记录" : "这个筛选下还没有记录")
                        .font(.system(size: 15))
                        .foregroundStyle(mood.stone)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .fullScreenCover(item: $detailItem, onDismiss: { Task { await loadHistory() } }) { item in
            MediaDetailSheet(item: item)
        }
        .sheet(item: $makeup, onDismiss: { Task { await loadHistory() } }) { item in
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
        }
        .buttonStyle(.plain)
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
                Text(item.placeName)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(nameColor)
                    .lineLimit(1)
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
                    Button("取消邀约", action: onCancel)
                        .font(.system(size: 14))
                        .foregroundStyle(actionColor)
                        .disabled(busy)
                        .padding(.horizontal, 8)
                }
                if item.status == "cancelled" {
                    Button("我们去把遗憾补上吧", action: onMakeUp)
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
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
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
