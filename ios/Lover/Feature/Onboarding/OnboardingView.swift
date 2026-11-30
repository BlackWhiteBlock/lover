import SwiftUI

/// 对齐 `OnboardingScreen.kt` 的昵称、性别、生日、空间名。可选头像上传留到头像切片。
struct OnboardingView: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices

    @State private var nickname = ""
    @State private var gender = "unspecified"
    @State private var birthday = Calendar.current.date(byAdding: .year, value: -20, to: Date()) ?? Date()
    @State private var spaceName = "我们的小宇宙"
    @State private var submitting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("创建我们的空间")
                    .font(.system(size: 28, weight: .semibold, design: .serif))
                    .foregroundStyle(mood.ink)
                    .frame(maxWidth: .infinity, alignment: .center)
                Text("先完善你的资料，再绑定另一半走进来")
                    .font(.system(size: 16))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.bottom, 16)
                SoftField(label: "昵称", text: $nickname, placeholder: "怎么称呼你", limit: 30)
                Text("性别")
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
                HStack(spacing: 8) {
                    GenderChip(title: "男", value: "male", selected: gender) { gender = $0 }
                    GenderChip(title: "女", value: "female", selected: gender) { gender = $0 }
                    GenderChip(title: "不愿透露", value: "unspecified", selected: gender) { gender = $0 }
                }
                DatePicker(
                    "生日",
                    selection: $birthday,
                    in: ...Date(),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .background(mood.softSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(mood.softOutline, lineWidth: 1)
                }
                SoftField(label: "空间昵称", text: $spaceName, placeholder: "我们的小宇宙", limit: 40)
                Button(submitting ? "创建中…" : "完成并进入") {
                    Task { await submit() }
                }
                .buttonStyle(LoverPrimaryButtonStyle())
                .disabled(nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || submitting)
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
    }

    private func submit() async {
        submitting = true
        defer { submitting = false }
        let name = spaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: birthday)
        let birthdayText = String(format: "%04d-%02d-%02d", parts.year ?? 2000, parts.month ?? 1, parts.day ?? 1)
        do {
            try await repository.completeOnboarding(
                nickname: nickname,
                gender: gender,
                birthday: birthdayText,
                spaceName: name.isEmpty ? "我们的小宇宙" : name
            )
        } catch {
            notices.error((error as? BackendError)?.message ?? "创建失败")
        }
    }
}

private struct GenderChip: View {
    @Environment(\.mood) private var mood
    var title: String
    var value: String
    var selected: String
    var onSelect: (String) -> Void

    var body: some View {
        let on = selected == value
        Button(title) { onSelect(value) }
            .font(.system(size: 14, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? mood.accent : mood.stone)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(on ? mood.blush : mood.softSurface, in: Capsule())
            .overlay {
                Capsule().stroke(on ? mood.soft.opacity(0.7) : mood.softOutline, lineWidth: 1)
            }
    }
}
