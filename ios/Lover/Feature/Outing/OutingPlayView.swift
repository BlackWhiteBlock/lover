import CoreLocation
import SwiftUI

// divergence: iOS 时光页仍是占位，这里不做「完成这次时光」的选图。
// 邀请勾选仍走同一接口：对方同意后由服务端决定是否创建待完成时光。
// 浮球固定在空间页右下角，安卓可以拖动 — 原因: 空间页还没有安卓那块可拖拽画布。

struct OutingPlaceDTO: Decodable, Identifiable, Equatable {
    var id: String
    var city: String = "南京"
    var name: String
    var blurb: String = ""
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

struct OutingCategoryItem: Decodable {
    var name: String = ""
}

struct OutingCategoryPage: Decodable {
    var items: [OutingCategoryItem] = []
}

struct VisitedPlacesPage: Decodable {
    var placeIds: [String] = []
}

struct OutingInviteDTO: Decodable {
    var id: String
    var status: String = "pending"
    var role: String = ""
    var place: OutingPlaceDTO
}

struct CurrentOutingPage: Decodable {
    var invite: OutingInviteDTO?
}

struct CreateOutingBody: Encodable {
    var placeId: String
    var recordMemory: Bool
}

struct EmptyJSON: Encodable {}

struct DiscardBody: Decodable {
    init() {}
    init(from decoder: Decoder) throws {}
}

struct OutingPlayView: View {
    @Environment(\.mood) private var mood
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRepository.self) private var repository

    @State private var places: [OutingPlaceDTO] = []
    @State private var categories: [String] = []
    @State private var visited: Set<String> = []
    @State private var invite: OutingInviteDTO?
    @State private var category = ""
    @State private var skipVisited = false
    @State private var radiusKm: Int?
    @State private var here: CLLocationCoordinate2D?
    @State private var drawnId: String?
    @State private var recordMemory = true
    @State private var cityNote = ""
    @State private var busy = false
    @State private var notice = ""
    private let locator = OnceLocation()

    var body: some View {
        let pool = drawPool
        let note = filterNote(pool: pool)
        let drawn = pool.first { $0.id == drawnId }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                cityRow
                if invite == nil {
                    if !categories.isEmpty {
                        chipRow(labels: ["全部"] + categories, selected: category.isEmpty ? "全部" : category) { label in
                            category = label == "全部" ? "" : label
                            keepDrawn(in: drawPool)
                        }
                    }
                    skipRow
                    chipRow(
                        labels: ["不限", "1 公里", "3 公里", "5 公里", "10 公里"],
                        selected: radiusLabel
                    ) { label in
                        Task { await chooseRadius(label) }
                    }
                    if !note.isEmpty {
                        Text(note)
                            .font(.system(size: 13))
                            .foregroundStyle(mood.stone)
                    }
                }
                placeCard(drawn ?? invite?.place, idle: invite == nil && drawn == nil ? "今天去哪儿" : "")
                actions(drawn: drawn, enabled: !pool.isEmpty && !busy)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 28)
        }
        .background(mood.background.ignoresSafeArea())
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
        }
        .padding(.top, 8)
    }

    private var cityRow: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("南京")
                    .font(.system(size: 22, weight: .regular, design: .serif))
                    .foregroundStyle(mood.accent)
                Spacer()
                Button("使用当前位置") { Task { await useCity() } }
                    .font(.system(size: 15))
                    .foregroundStyle(mood.soft)
            }
            if !cityNote.isEmpty {
                Text(cityNote)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
            }
        }
    }

    private var skipRow: some View {
        Button {
            skipVisited.toggle()
            keepDrawn(in: drawPool)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: skipVisited ? "checkmark.square.fill" : "square")
                    .foregroundStyle(skipVisited ? mood.soft : mood.stone.opacity(0.45))
                Text("不去已经去过的")
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
            }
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

    @ViewBuilder
    @ViewBuilder
    private func actions(drawn: OutingPlaceDTO?, enabled: Bool) -> some View {
        if invite == nil {
            if drawn == nil {
                roseButton("去哪玩", enabled: enabled) { pickNext() }
            } else {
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
                    Task { await run("已邀请，等 TA 回应") { try await repository.createOuting(placeId: id, recordMemory: recordMemory) } }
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

    private func chipRow(labels: [String], selected: String, onSelect: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(labels, id: \.self) { label in
                    let on = label == selected
                    Button(label) { onSelect(label) }
                        .font(.system(size: 13))
                        .foregroundStyle(on ? Color.white : mood.stone)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(on ? mood.soft : mood.blush, in: Capsule())
                        .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func placeCard(_ place: OutingPlaceDTO?, idle: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(Color(hex: 0x4A2A32))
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
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
    }

    private var drawPool: [OutingPlaceDTO] {
        places.filter { place in
            if !category.isEmpty && place.category != category { return false }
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
        let byCategory = category.isEmpty ? places : places.filter { $0.category == category }
        if !category.isEmpty && byCategory.isEmpty { return "这一类还没有地点" }
        let byVisited = skipVisited ? byCategory.filter { !visited.contains($0.id) } : byCategory
        if skipVisited && byVisited.isEmpty && !byCategory.isEmpty { return "去过的都抽过了" }
        if radiusKm != nil && here == nil { return "要按距离抽，需要允许定位" }
        let located = byVisited.filter { $0.latitude != nil && $0.longitude != nil }
        if radiusKm != nil && located.isEmpty && !byVisited.isEmpty { return "这些地点还没能定位，暂时不能按距离抽" }
        if radiusKm != nil && pool.isEmpty { return "这个范围内还没有地点" }
        return ""
    }

    private func keepDrawn(in pool: [OutingPlaceDTO]) {
        if let drawnId, !pool.contains(where: { $0.id == drawnId }) {
            self.drawnId = nil
        }
    }

    private func pickNext() {
        let pool = drawPool
        let others = pool.filter { $0.id != drawnId }
        let source = others.isEmpty ? pool : others
        drawnId = source.randomElement()?.id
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
            categories = try await repository.outingCategories()
            visited = Set(try await repository.visitedOutingPlaces())
            invite = try await repository.currentOuting()?.takeIfPending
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
        guard let location = await locator.request() else {
            cityNote = "现在先从南京抽"
            return
        }
        here = location.coordinate
        let city = (try? await CLGeocoder().reverseGeocodeLocation(location).first?.locality) ?? ""
        cityNote = city.contains("南京") ? "" : "现在先从南京抽"
    }

    private func run(_ success: String, _ work: () async throws -> Void) async {
        if busy { return }
        busy = true
        notice = ""
        defer { busy = false }
        do {
            try await work()
            notice = success
            invite = try await repository.currentOuting()?.takeIfPending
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

private final class OnceLocation: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation?, Never>?

    func request() async -> CLLocation? {
        manager.delegate = self
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted { return nil }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            if status == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied, .restricted:
            finish(nil)
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        finish(locations.last)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil)
    }

    private func finish(_ location: CLLocation?) {
        continuation?.resume(returning: location)
        continuation = nil
    }
}
