import SwiftUI

/// 本轮只做短信登录。一键登录是切片 4，按钮不出现。
struct AuthView: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices

    @State private var phone = ""
    @State private var code = ""
    @State private var message: String?
    @State private var cooldown = 0
    @State private var busy = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [mood.blush, mood.background], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            Circle()
                .fill(mood.peach.opacity(0.45))
                .frame(width: 210, height: 210)
                .offset(x: 150, y: -280)
            VStack(spacing: 36) {
                LoverWordmark()
                VStack(alignment: .leading, spacing: 16) {
                    Text("欢迎回来")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(mood.ink)
                    Text("用手机号进入两个人的专属世界")
                        .font(.system(size: 16))
                        .foregroundStyle(mood.stone)
                    SoftField(
                        label: "手机号",
                        text: $phone,
                        placeholder: "请输入手机号",
                        keyboard: .phonePad,
                        limit: 11
                    )
                    HStack(alignment: .bottom, spacing: 10) {
                        SoftField(
                            label: "验证码",
                            text: $code,
                            keyboard: .numberPad,
                            limit: 6
                        )
                        Button(cooldown > 0 ? "\(cooldown)s" : "获取") {
                            Task { await sendCode() }
                        }
                        .buttonStyle(LoverTonalButtonStyle())
                        .disabled(phone.count != 11 || cooldown > 0 || busy)
                        .padding(.bottom, 2)
                    }
                    Button(busy ? "登录中…" : "登录 / 注册") {
                        Task { await login() }
                    }
                    .buttonStyle(LoverPrimaryButtonStyle())
                    .disabled(phone.count != 11 || code.count != 6 || busy)
                    if let message {
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundStyle(mood.error)
                    }
                }
                .padding(26)
                .frame(maxWidth: 440)
                .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
                .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
            }
            .padding(24)
        }
        .onChange(of: phone) { _, value in
            let digits = value.filter(\.isNumber)
            if digits != value { phone = String(digits.prefix(11)) }
        }
        .onChange(of: code) { _, value in
            let digits = value.filter(\.isNumber)
            if digits != value { code = String(digits.prefix(6)) }
        }
    }

    private func sendCode() async {
        guard cooldown == 0 else { return }
        message = nil
        busy = true
        defer { busy = false }
        do {
            let response = try await repository.sendSms(phone: phone)
            notices.info("验证码已发送")
            let seconds = (response.cooldownSeconds ?? 0) > 0 ? (response.cooldownSeconds ?? 60) : 60
            Task { await runCooldown(seconds) }
        } catch {
            message = (error as? BackendError)?.message ?? "发送失败"
        }
    }

    private func runCooldown(_ seconds: Int) async {
        cooldown = seconds
        while cooldown > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            cooldown -= 1
        }
    }

    private func login() async {
        message = nil
        notices.clear()
        busy = true
        defer { busy = false }
        do {
            try await repository.login(phone: phone, code: code)
        } catch {
            message = (error as? BackendError)?.message ?? "登录失败"
        }
    }
}

struct LoverPrimaryButtonStyle: ButtonStyle {
    @Environment(\.mood) private var mood
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.white.opacity(isEnabled ? 1 : 0.7))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(mood.soft.opacity(isEnabled ? 1 : 0.45), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct LoverTonalButtonStyle: ButtonStyle {
    @Environment(\.mood) private var mood
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(mood.soft)
            .frame(width: 88, height: 56)
            .background(mood.blush.opacity(isEnabled ? 1 : 0.5), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}
