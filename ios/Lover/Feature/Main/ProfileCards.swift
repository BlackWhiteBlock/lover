import PhotosUI
import SwiftUI

enum CoupleBondMode {
    case empty, linking, bound
}

struct EmptyCoupleCard: View {
    @Environment(\.mood) private var mood
    var spaceName: String
    var meNickname: String
    var meAvatarUrl: String?
    var outgoing: OutgoingBind?
    var onEdit: () -> Void
    var onMeAvatarClick: () -> Void
    var onBind: () -> Void
    var onCancelOutgoing: (() -> Void)?

    var body: some View {
        let outgoingLabel = outgoing.map { bindInviterLabel($0.targetNickname, $0.targetPhone) }
        cardChrome(onEdit: onEdit) {
            if let outgoing, let outgoingLabel {
                CoupleBondVisual(
                    mode: .linking,
                    leftNickname: meNickname,
                    leftAvatarUrl: meAvatarUrl,
                    rightNickname: outgoing.targetNickname.isEmpty ? outgoingLabel : outgoing.targetNickname,
                    rightAvatarUrl: outgoing.targetAvatarUrl,
                    onLeftAvatarClick: onMeAvatarClick
                )
                Text(spaceName)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                Text("已向 \(outgoingLabel) 发送绑定邀请")
                    .font(.system(size: 16))
                    .foregroundStyle(mood.stone)
                    .multilineTextAlignment(.center)
                Text("状态：等待对方确认")
                    .font(.system(size: 13))
                    .foregroundStyle(mood.soft)
                if let onCancelOutgoing {
                    Button("取消请求", action: onCancelOutgoing)
                        .foregroundStyle(mood.soft)
                }
            } else {
                CoupleBondVisual(
                    mode: .empty,
                    leftNickname: meNickname,
                    leftAvatarUrl: meAvatarUrl,
                    rightNickname: "?",
                    rightAvatarUrl: nil,
                    placeholderRight: true,
                    onLeftAvatarClick: onMeAvatarClick
                )
                Text(spaceName)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                Text("现在还没有我们喔，快去绑定另一半吧")
                    .font(.system(size: 16))
                    .foregroundStyle(mood.stone)
                    .multilineTextAlignment(.center)
                Button("绑定另一半", action: onBind)
                    .buttonStyle(LoverPrimaryButtonStyle())
            }
        }
    }
}

struct IncomingCoupleCard: View {
    @Environment(\.mood) private var mood
    var spaceName: String
    var meNickname: String
    var meAvatarUrl: String?
    var inviterNickname: String
    var inviterAvatarUrl: String?
    var inviterLabel: String
    var onEdit: () -> Void
    var onMeAvatarClick: () -> Void
    var onAccept: () -> Void
    var onReject: () -> Void

    var body: some View {
        cardChrome(onEdit: onEdit) {
            CoupleBondVisual(
                mode: .linking,
                leftNickname: inviterNickname.isEmpty ? "对方" : inviterNickname,
                leftAvatarUrl: inviterAvatarUrl,
                rightNickname: meNickname,
                rightAvatarUrl: meAvatarUrl,
                onRightAvatarClick: onMeAvatarClick
            )
            Text(spaceName)
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)
            Text("\(inviterLabel)邀请您绑定")
                .font(.system(size: 16))
                .foregroundStyle(mood.stone)
                .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button("拒绝", action: onReject)
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .foregroundStyle(mood.ink)
                    .background(Color.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(mood.softOutline, lineWidth: 1)
                    }
                Button("同意", action: onAccept)
                    .buttonStyle(LoverPrimaryButtonStyle())
            }
        }
    }
}

struct BoundCoupleCard: View {
    @Environment(\.mood) private var mood
    var spaceName: String
    var togetherDate: String?
    var lovingDays: Int?
    var meNickname: String
    var meAvatarUrl: String?
    var partnerNickname: String
    var partnerAvatarUrl: String?
    var coupleCoverUrl: String?
    var onEdit: () -> Void
    var onMeAvatarClick: () -> Void

    var body: some View {
        cardChrome(onEdit: onEdit) {
            CoupleBondVisual(
                mode: .bound,
                leftNickname: meNickname,
                leftAvatarUrl: meAvatarUrl,
                rightNickname: partnerNickname,
                rightAvatarUrl: partnerAvatarUrl,
                coupleCoverUrl: coupleCoverUrl,
                onLeftAvatarClick: onMeAvatarClick
            )
            Text(spaceName)
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .multilineTextAlignment(.center)
            Text(togetherDateLabel(togetherDate, lovingDays))
                .foregroundStyle(mood.stone)
                .multilineTextAlignment(.center)
        }
    }
}

struct CoupleBondVisual: View {
    @Environment(\.mood) private var mood
    var mode: CoupleBondMode
    var leftNickname: String
    var leftAvatarUrl: String?
    var rightNickname: String
    var rightAvatarUrl: String?
    var coupleCoverUrl: String? = nil
    var placeholderRight = false
    var onLeftAvatarClick: (() -> Void)? = nil
    var onRightAvatarClick: (() -> Void)? = nil

    var body: some View {
        switch mode {
        case .bound:
            VStack(spacing: 10) {
                if let coupleCoverUrl, !coupleCoverUrl.isEmpty {
                    RemoteImage(urlString: coupleCoverUrl)
                        .frame(width: 90, height: 90)
                        .clipShape(Circle())
                        .padding(3)
                        .background(.white, in: Circle())
                }
                ZStack {
                    PersonAvatar(nickname: leftNickname, avatarUrl: leftAvatarUrl, onClick: onLeftAvatarClick)
                        .frame(width: 72, height: 72)
                        .offset(x: -29)
                    PersonAvatar(nickname: rightNickname, avatarUrl: rightAvatarUrl, onClick: onRightAvatarClick)
                        .frame(width: 72, height: 72)
                        .offset(x: 29)
                }
                .frame(width: 130, height: 72)
                Text("\(profileDisplayName(leftNickname)) · \(profileDisplayName(rightNickname))")
                    .font(.system(size: 14))
                    .foregroundStyle(mood.stone)
                    .lineLimit(1)
            }
        case .linking:
            HStack(alignment: .top, spacing: 6) {
                PersonAvatarWithName(nickname: leftNickname, avatarUrl: leftAvatarUrl, onAvatarClick: onLeftAvatarClick)
                LinkingPulse()
                    .padding(.top, 28)
                PersonAvatarWithName(nickname: rightNickname, avatarUrl: rightAvatarUrl, onAvatarClick: onRightAvatarClick)
            }
        case .empty:
            HStack(alignment: .top, spacing: 18) {
                PersonAvatarWithName(nickname: leftNickname, avatarUrl: leftAvatarUrl, onAvatarClick: onLeftAvatarClick)
                PersonAvatarWithName(
                    nickname: rightNickname,
                    avatarUrl: nil,
                    placeholderMark: placeholderRight,
                    onAvatarClick: onRightAvatarClick
                )
            }
        }
    }
}

struct AvatarEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(NoticeCenter.self) private var notices
    var nickname: String
    var currentAvatarUrl: String?
    var onSave: (Data) async -> Bool
    @State private var preview: UIImage?
    @State private var jpeg: Data?
    @State private var picker: PhotosPickerItem?
    @State private var loadedPicker: PhotosPickerItem?
    @State private var busy = false

    private var loadingPhoto: Bool { picker != loadedPicker }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("修改个人头像")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("选择一张照片作为你的个人头像，绑定后双方都能看到")
                        .foregroundStyle(mood.stone)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PhotosPicker(selection: $picker, matching: .images) {
                        avatarPreview
                    }
                    .buttonStyle(.plain)
                    PhotosPicker(selection: $picker, matching: .images) {
                        Text("点击选择新头像")
                            .font(.footnote)
                            .foregroundStyle(mood.stone)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    Button(busy ? "保存中…" : (loadingPhoto ? "读取照片中…" : "保存头像")) {
                        Task { await save() }
                    }
                    .buttonStyle(LoverPrimaryButtonStyle())
                    .disabled(jpeg == nil || busy || loadingPhoto)
                }
                .padding(24)
                .loverSheetContentHeight()
            }
            .disabled(busy)
            .background(mood.background.ignoresSafeArea())
            .overlay { LoverNoticeBanner() }
            .interactiveDismissDisabled(busy)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.disabled(busy)
                }
            }
            .task(id: picker) { await load(picker) }
        }
        .loverAdaptiveSheet()
    }

    @ViewBuilder
    private var avatarPreview: some View {
        ZStack {
            Circle().fill(mood.blush)
            if let preview {
                Image(uiImage: preview).resizable().scaledToFill()
            } else if let currentAvatarUrl, !currentAvatarUrl.isEmpty {
                RemoteImage(urlString: currentAvatarUrl).scaledToFill()
            } else {
                Text(profileDisplayName(nickname).prefix(1).description)
                    .font(.system(size: 40, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 120, height: 120)
        .clipShape(Circle())
    }

    private func load(_ item: PhotosPickerItem?) async {
        defer {
            if !Task.isCancelled, picker == item { loadedPicker = item }
        }
        guard let item else { return }
        let file = try? await item.loadTransferable(type: GalleryFile.self)
        guard !Task.isCancelled, picker == item else { return }
        guard let file, !file.isVideo,
              let image = UIImage(data: file.data),
              let data = image.jpegData(compressionQuality: 0.86) else {
            notices.error("无法读取照片，请重新选择")
            return
        }
        preview = image
        jpeg = data
    }

    private func save() async {
        guard let jpeg, !busy, !loadingPhoto else { return }
        busy = true
        let saved = await onSave(jpeg)
        busy = false
        if saved { dismiss() }
    }
}

struct PersonalCardEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(NoticeCenter.self) private var notices
    var initialName: String
    var currentAvatarUrl: String?
    var solo: Bool
    var onSave: (String, Data?) async -> Bool
    @State private var name = ""
    @State private var seeded = false
    @State private var preview: UIImage?
    @State private var jpeg: Data?
    @State private var picker: PhotosPickerItem?
    @State private var loadedPicker: PhotosPickerItem?
    @State private var busy = false

    private var loadingPhoto: Bool { picker != loadedPicker }

    private var defaultName: String { solo ? "我的小宇宙" : "我们的小宇宙" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("编辑我的空间")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                    Text("可以更换头像和空间名称，绑定后双方还会有共同的空间设置")
                        .foregroundStyle(mood.stone)
                    VStack(spacing: 10) {
                        PhotosPicker(selection: $picker, matching: .images) {
                            ZStack {
                                Circle().fill(mood.blush)
                                if let preview {
                                    Image(uiImage: preview).resizable().scaledToFill()
                                } else if let currentAvatarUrl, !currentAvatarUrl.isEmpty {
                                    RemoteImage(urlString: currentAvatarUrl).scaledToFill()
                                } else {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 28))
                                        .foregroundStyle(mood.soft)
                                }
                            }
                            .frame(width: 104, height: 104)
                            .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        PhotosPicker(selection: $picker, matching: .images) {
                            Text("点击更换头像")
                                .font(.footnote)
                                .foregroundStyle(mood.stone)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity)
                    SoftField(label: "空间名称", text: $name, placeholder: defaultName, limit: 40)
                    Button(busy ? "保存中…" : (loadingPhoto ? "读取照片中…" : "保存")) {
                        Task { await save() }
                    }
                    .buttonStyle(LoverPrimaryButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy || loadingPhoto)
                }
                .padding(24)
                .loverSheetContentHeight()
            }
            .disabled(busy)
            .background(mood.background.ignoresSafeArea())
            .overlay { LoverNoticeBanner() }
            .interactiveDismissDisabled(busy)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.disabled(busy)
                }
            }
            .onAppear {
                guard !seeded else { return }
                seeded = true
                name = initialName
            }
            .task(id: picker) { await load(picker) }
        }
        .loverAdaptiveSheet()
    }

    private func load(_ item: PhotosPickerItem?) async {
        defer {
            if !Task.isCancelled, picker == item { loadedPicker = item }
        }
        guard let item else { return }
        let file = try? await item.loadTransferable(type: GalleryFile.self)
        guard !Task.isCancelled, picker == item else { return }
        guard let file, !file.isVideo,
              let image = UIImage(data: file.data),
              let data = image.jpegData(compressionQuality: 0.86) else {
            notices.error("无法读取照片，请重新选择")
            return
        }
        preview = image
        jpeg = data
    }

    private func save() async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !busy, !loadingPhoto else { return }
        busy = true
        let saved = await onSave(trimmed, jpeg)
        busy = false
        if saved { dismiss() }
    }
}

struct CoupleCardEditSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(NoticeCenter.self) private var notices
    var initialName: String
    var initialTogetherDate: String?
    var currentCoverUrl: String?
    var onSave: (String, String?, Data?, Bool) async -> Bool
    @State private var name = ""
    @State private var seeded = false
    @State private var together = Date()
    @State private var dateTouched = false
    @State private var preview: UIImage?
    @State private var jpeg: Data?
    @State private var clearCover = false
    @State private var picker: PhotosPickerItem?
    @State private var loadedPicker: PhotosPickerItem?
    @State private var busy = false

    private var loadingPhoto: Bool { picker != loadedPicker }

    private var hasCover: Bool {
        preview != nil || (!clearCover && !(currentCoverUrl ?? "").isEmpty)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("编辑我们")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                    Text("情侣头像仅影响你这边的展示；空间名称与在一起的日子会同步给双方")
                        .foregroundStyle(mood.stone)
                    VStack(spacing: 10) {
                        PhotosPicker(selection: $picker, matching: .images) {
                            ZStack {
                                Circle().fill(mood.blush)
                                if let preview {
                                    Image(uiImage: preview).resizable().scaledToFill()
                                } else if !clearCover, let currentCoverUrl, !currentCoverUrl.isEmpty {
                                    RemoteImage(urlString: currentCoverUrl).scaledToFill()
                                } else {
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 28))
                                        .foregroundStyle(mood.soft)
                                }
                            }
                            .frame(width: 104, height: 104)
                            .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        PhotosPicker(selection: $picker, matching: .images) {
                            Text(hasCover ? "点击更换情侣头像" : "设置一张我们一起的照片")
                                .font(.footnote)
                                .foregroundStyle(mood.stone)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        if hasCover {
                            Button("取消情侣头像") {
                                picker = nil
                                preview = nil
                                jpeg = nil
                                clearCover = true
                            }
                            .foregroundStyle(mood.stone)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    SoftField(label: "空间名称", text: $name, placeholder: "我们的小宇宙", limit: 40)
                    LoverDateField(
                        label: "在一起的那天",
                        selection: Binding(
                            get: { together },
                            set: {
                                together = $0
                                dateTouched = true
                            }
                        ),
                        maxDate: Date()
                    )
                    if (initialTogetherDate ?? "").isEmpty && !dateTouched {
                        Text("尚未设置在一起的日子，选择日期后保存即可同步给双方")
                            .font(.footnote)
                            .foregroundStyle(mood.stone)
                    }
                    Button(busy ? "保存中…" : (loadingPhoto ? "读取照片中…" : "保存")) {
                        Task { await save() }
                    }
                    .buttonStyle(LoverPrimaryButtonStyle())
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy || loadingPhoto)
                }
                .padding(24)
                .loverSheetContentHeight()
            }
            .disabled(busy)
            .background(mood.background.ignoresSafeArea())
            .overlay { LoverNoticeBanner() }
            .interactiveDismissDisabled(busy)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }.disabled(busy)
                }
            }
            .onAppear {
                guard !seeded else { return }
                seeded = true
                name = initialName
                if let raw = initialTogetherDate, let date = profileDate(raw) {
                    together = date
                } else {
                    together = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
                }
            }
            .task(id: picker) { await load(picker) }
        }
        .loverAdaptiveSheet()
    }

    private func load(_ item: PhotosPickerItem?) async {
        defer {
            if !Task.isCancelled, picker == item { loadedPicker = item }
        }
        guard let item else { return }
        let file = try? await item.loadTransferable(type: GalleryFile.self)
        guard !Task.isCancelled, picker == item else { return }
        guard let file, !file.isVideo,
              let image = UIImage(data: file.data),
              let data = image.jpegData(compressionQuality: 0.86) else {
            notices.error("无法读取照片，请重新选择")
            return
        }
        preview = image
        jpeg = data
        clearCover = false
    }

    private func save() async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !busy, !loadingPhoto else { return }
        let dateToSave: String? = {
            if dateTouched { return profileDayString(together) }
            if let initialTogetherDate, !initialTogetherDate.isEmpty { return initialTogetherDate }
            return nil
        }()
        busy = true
        let saved = await onSave(trimmed, dateToSave, jpeg, clearCover && jpeg == nil)
        busy = false
        if saved { dismiss() }
    }
}

private struct PersonAvatarWithName: View {
    @Environment(\.mood) private var mood
    var nickname: String
    var avatarUrl: String?
    var placeholderMark = false
    var onAvatarClick: (() -> Void)?

    var body: some View {
        VStack(spacing: 8) {
            PersonAvatar(
                nickname: nickname,
                avatarUrl: avatarUrl,
                placeholderMark: placeholderMark,
                onClick: onAvatarClick
            )
            .frame(width: 72, height: 72)
            Text(placeholderMark ? "待绑定" : profileDisplayName(nickname))
                .font(.system(size: 12))
                .foregroundStyle(mood.stone)
                .lineLimit(1)
                .frame(maxWidth: 96)
        }
    }
}

struct PersonAvatar: View {
    @Environment(\.mood) private var mood
    var nickname: String
    var avatarUrl: String?
    var placeholderMark = false
    var onClick: (() -> Void)? = nil

    var body: some View {
        let face = ZStack {
            Circle().fill(placeholderMark ? mood.blush : mood.soft.opacity(0.9))
            if let avatarUrl, !avatarUrl.isEmpty, !placeholderMark {
                RemoteImage(urlString: avatarUrl).scaledToFill()
            } else if placeholderMark {
                Text("?")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(mood.soft)
            } else {
                Text(profileDisplayName(nickname).prefix(1).description)
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
            }
        }
        .clipShape(Circle())
        .padding(3)
        .background(.white, in: Circle())

        if let onClick {
            Button(action: onClick) { face }.buttonStyle(.plain)
        } else {
            face
        }
    }
}

private struct LinkingPulse: View {
    @Environment(\.mood) private var mood

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let travel = t.truncatingRemainder(dividingBy: 1.4) / 1.4
            let glow = 0.35 + 0.65 * abs(sin(t * .pi / 0.9))
            ZStack {
                Capsule()
                    .fill(mood.soft.opacity(0.22 * glow))
                    .frame(height: 2)
                HStack {
                    ForEach(0..<3, id: \.self) { index in
                        let phase = (travel + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                        let alpha = max(0.2, 1 - abs(phase - 0.5) * 2)
                        Circle()
                            .fill(mood.soft.opacity(alpha * glow))
                            .frame(width: 6, height: 6)
                        if index < 2 { Spacer() }
                    }
                }
                Image(systemName: "heart.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(mood.soft.opacity(0.55 + 0.35 * glow))
                    .offset(x: (travel - 0.5) * 36)
                    .scaleEffect(0.85 + 0.2 * glow)
            }
            .frame(width: 56, height: 20)
        }
    }
}

private func cardChrome<Content: View>(onEdit: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) -> some View {
    CardChrome(onEdit: onEdit, content: content)
}

private struct CardChrome<Content: View>: View {
    @Environment(\.mood) private var mood
    var onEdit: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 14) {
            content()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 28)
        .padding(.vertical, 28)
        .background(mood.blush.opacity(0.85), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay(alignment: .topTrailing) {
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(mood.accent.opacity(0.75))
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(LoverPressStyle())
            .accessibilityLabel("编辑资料")
            .padding(6)
        }
    }
}

func bindInviterLabel(_ nickname: String, _ phone: String) -> String {
    let name = nickname.isEmpty ? "对方" : nickname
    let digits = phone.filter(\.isNumber)
    let tail = digits.isEmpty ? "????" : String(digits.suffix(4))
    return "\(name)(\(tail))"
}

func profileDisplayName(_ nickname: String) -> String {
    let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
    let value = trimmed.isEmpty ? "我" : trimmed
    return String(value.prefix(12))
}

func togetherDateLabel(_ togetherDate: String?, _ lovingDays: Int?) -> String {
    guard let togetherDate, !togetherDate.isEmpty else { return "我们一起的时间还未设置" }
    let pretty = togetherDate.replacingOccurrences(of: "-", with: ".")
    if let lovingDays, lovingDays > 0 {
        return "在一起第 \(lovingDays) 天 · \(pretty)"
    }
    return "在一起自 \(pretty)"
}

private func profileDate(_ raw: String) -> Date? {
    let day = String(raw.prefix(10))
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.date(from: day)
}

private func profileDayString(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
}
