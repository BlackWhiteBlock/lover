import PhotosUI
import SwiftUI

/// 对齐 `OnboardingScreen.kt` 的可选头像、昵称、性别、生日、空间名。
struct OnboardingView: View {
    // 建档局部使用安卓粉色色板，不改变根界面会话主题。
    private let mood = MoodPalette.couple
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices

    @State private var nickname = ""
    @State private var gender = "unspecified"
    @State private var birthday = Calendar.current.date(byAdding: .year, value: -20, to: Date()) ?? Date()
    @State private var spaceName = "我们的小宇宙"
    @State private var submitting = false
    @State private var avatarPreview: UIImage?
    @State private var avatarJPEG: Data?
    @State private var avatarItem: PhotosPickerItem?
    @State private var loadedAvatar: PhotosPickerItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 2) {
                Text("创建我们的空间")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(mood.ink)
                    .frame(maxWidth: .infinity, alignment: .center)
                Text("先完善你的资料，再绑定另一半走进来")
                    .font(.system(size: 16))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(.bottom, 16)
                PhotosPicker(selection: $avatarItem, matching: .images) {
                    ZStack(alignment: .bottomTrailing) {
                        ZStack {
                            Circle()
                                .fill(mood.blush)
                                .overlay {
                                    Circle().stroke(mood.softOutline.opacity(0.8), lineWidth: 2)
                                }
                            if let avatarPreview {
                                Image(uiImage: avatarPreview)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                Image("LoverLogo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 52, height: 52)
                            }
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                        Image(systemName: "camera.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(mood.soft, in: Circle())
                            .overlay { Circle().stroke(.white, lineWidth: 2) }
                    }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 12)
                SoftField(label: "昵称", text: $nickname, placeholder: "怎么称呼你", limit: 30)
                Text("性别")
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
                HStack(spacing: 8) {
                    GenderChip(title: "男", value: "male", selected: gender) { gender = $0 }
                    GenderChip(title: "女", value: "female", selected: gender) { gender = $0 }
                    GenderChip(title: "不愿透露", value: "unspecified", selected: gender) { gender = $0 }
                }
                LoverDateField(label: "生日", selection: $birthday, maxDate: Date())
                SoftField(label: "空间昵称", text: $spaceName, placeholder: "我们的小宇宙", limit: 40)
                Button(submitting ? "创建中…" : "完成并进入") {
                    Task { await submit() }
                }
                .buttonStyle(LoverPrimaryButtonStyle())
                .disabled(nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || submitting || loadedAvatar != avatarItem)
                .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .padding(.bottom, 40)
            .frame(maxWidth: 448)
            .frame(maxWidth: .infinity)
        }
        .background {
            LinearGradient(
                colors: [mood.blush.opacity(0.55), mood.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .environment(\.mood, mood)
        .tint(mood.accent)
        .task(id: avatarItem) { await loadAvatar(avatarItem) }
    }

    private func submit() async {
        submitting = true
        defer { submitting = false }
        let name = spaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let birthdayText = dayString(birthday)
        do {
            try await repository.completeOnboarding(
                nickname: nickname,
                gender: gender,
                birthday: birthdayText,
                spaceName: name.isEmpty ? "我们的小宇宙" : name
            )
            if let avatarJPEG {
                do {
                    try await repository.updateAvatar(data: avatarJPEG)
                } catch {
                    notices.error((error as? BackendError)?.message ?? "头像上传失败，可稍后在资料里重试")
                }
            }
        } catch {
            notices.error((error as? BackendError)?.message ?? "创建失败")
        }
    }

    private func loadAvatar(_ item: PhotosPickerItem?) async {
        guard let item else { loadedAvatar = nil; return }
        let data = await GalleryFile.photoJPEG(item, longEdge: 1024)
        guard !Task.isCancelled, avatarItem == item else { return }
        loadedAvatar = item
        guard let data, let image = UIImage(data: data) else {
            notices.error("无法读取照片，请重新选择")
            return
        }
        avatarPreview = image
        avatarJPEG = data
    }
}

private struct GenderChip: View {
    @Environment(\.mood) private var mood
    var title: String
    var value: String
    var selected: String
    var onSelect: (String) -> Void

    var body: some View {
        LoverEditorChip(label: title, selected: selected == value) { onSelect(value) }
    }
}
