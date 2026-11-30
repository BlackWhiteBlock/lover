import SwiftUI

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
    @Environment(AppRepository.self) private var repository
    @State private var tab = MainTab.home

    private var solo: Bool { !repository.session.linked }

    var body: some View {
        ZStack(alignment: .bottom) {
            mood.background.ignoresSafeArea()
            Group {
                switch tab {
                case .home:
                    HomeShellPage()
                case .timeline:
                    PlaceholderPage(
                        title: solo ? "时光" : "相爱时光",
                        subtitle: solo ? "Quiet Moments" : "Visual Memories",
                        empty: solo ? "选择照片或视频，记录这一刻" : "选择照片或视频，记录共同的故事"
                    )
                case .anniversary:
                    PlaceholderPage(
                        title: solo ? "纪念日" : "爱的纪念日",
                        subtitle: solo ? "Gentle Dates" : "Eternal Dates",
                        empty: "把重要的日子珍藏在这里"
                    )
                case .letters:
                    PlaceholderPage(
                        title: solo ? "为爱信封" : "爱的信封",
                        subtitle: solo ? "Letters to Love" : "Secret Letters",
                        empty: "给 TA 写第一封信吧"
                    )
                case .profile:
                    PlaceholderPage(
                        title: solo ? "我的小宇宙" : "我们的小宇宙",
                        subtitle: solo ? "My Soft World" : "Our Private World",
                        empty: nil
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.bottom, 96)
            tabBar
        }
        .onChange(of: repository.session.accessToken) { _, token in
            if token == nil { tab = .home }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { item in
                let selected = tab == item
                Button {
                    tab = item
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 20))
                            .scaleEffect(selected ? 1.06 : 1)
                            .foregroundStyle(selected ? mood.soft : mood.stone)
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
    @State private var showOuting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                LoverBrandRow()
                Spacer()
                dateBlock
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)
            Text("近期掠影")
                .font(.system(size: 16, weight: .medium, design: .serif))
                .foregroundStyle(mood.accent.opacity(0.55))
                .padding(.horizontal, 22)
                .padding(.top, 12)
            emptyLine("还没有影像，存下第一个瞬间吧")
            Spacer()
            if repository.session.linked {
                HStack {
                    Spacer()
                    Button {
                        showOuting = true
                    } label: {
                        Text("去哪玩")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .background(mood.soft, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 8)
            }
        }
        .fullScreenCover(isPresented: $showOuting) {
            OutingPlayView()
        }
    }

    private var dateBlock: some View {
        let today = Date()
        let weekday = chineseWeekday(today)
        let day = Calendar.current.component(.day, from: today)
        let month = Calendar.current.component(.month, from: today)
        let year = Calendar.current.component(.year, from: today)
        let months = ["一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月"]
        return VStack(alignment: .trailing, spacing: 1) {
            Text(weekday)
                .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .medium))
                .tracking(3)
                .foregroundStyle(mood.soft.opacity(0.85))
            Text("\(day)")
                .font(mood.solo ? LoverFont.garamond(30) : .system(size: 30, weight: .regular, design: .serif))
                .foregroundStyle(mood.accent.opacity(0.88))
            Text("\(months[month - 1]) · \(year)")
                .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .light))
                .tracking(1.2)
                .foregroundStyle(mood.stone.opacity(0.65))
        }
    }
}

private struct PlaceholderPage: View {
    @Environment(\.mood) private var mood
    var title: String
    var subtitle: String
    var empty: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(mood.solo ? LoverFont.garamond(28) : .system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(mood.accent.opacity(0.92))
                Text(subtitle.uppercased())
                    .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(mood.stone)
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 18)
            if let empty {
                emptyLine(empty)
            }
            Spacer()
        }
    }
}

private struct EmptyLine: View {
    @Environment(\.mood) private var mood
    var text: String
    var body: some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(mood.stone)
            .frame(maxWidth: .infinity)
            .padding(.top, 28)
    }
}

private func emptyLine(_ text: String) -> some View {
    EmptyLine(text: text)
}

private func chineseWeekday(_ date: Date) -> String {
    let map = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    let weekday = Calendar.current.component(.weekday, from: date)
    let index = (weekday + 5) % 7
    return map[index]
}
