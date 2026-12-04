import SwiftUI
import UIKit

/// 对齐安卓登录页：一键登录为主，短信为兜底。未链入阿里云 SDK 时按钮显示暂不可用并展开验证码。
struct AuthView: View {
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices

    @State private var phone = ""
    @State private var code = ""
    @State private var message: String?
    @State private var cooldown = 0
    @State private var busy = false
    @State private var showSms = false
    @State private var agreed = false
    @State private var agreementAction: String?
    @State private var legalPage: LegalPage?
    @State private var pnvsReady = false
    @State private var pnvsHint: String?
    @State private var privacyURL = ""
    @State private var termsURL = ""

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 36) {
                            Spacer(minLength: 0)
                            LoverWordmark()
                            loginCard
                            Spacer(minLength: 0)
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: geo.size.height)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo("auth-login", anchor: .bottom)
                        }
                    }
                }
            }
            .background {
                ZStack {
                    LinearGradient(colors: [mood.blush, mood.background], startPoint: .top, endPoint: .bottom)
                    Circle()
                        .fill(mood.peach.opacity(0.45))
                        .frame(width: 210, height: 210)
                        .offset(x: 150, y: -280)
                }
                .ignoresSafeArea()
            }
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { dismissKeyboard() }
                        .font(.system(size: 16, weight: .semibold))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { await preparePnvs() }
        .overlay {
            if agreementAction != nil {
                agreementConfirm
            }
        }
        .fullScreenCover(item: $legalPage) { page in
            LegalDocumentPage(title: page.title, url: page.url)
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

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("欢迎回来")
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .foregroundStyle(mood.ink)
            Text("用手机号进入两个人的专属世界")
                .font(.system(size: 16))
                .foregroundStyle(mood.stone)
            Button(oneTapTitle) { Task { await oneTap() } }
                .buttonStyle(LoverPrimaryButtonStyle())
                .disabled(!pnvsReady || busy)
            if let pnvsHint {
                Text(pnvsHint)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.stone)
            }
            if !showSms {
                Button("其他手机号 / 验证码登录") { showSms = true }
                    .font(.system(size: 15))
                    .foregroundStyle(mood.stone)
                    .frame(maxWidth: .infinity)
            }
            if showSms {
                smsForm
            }
        }
        .padding(26)
        .frame(maxWidth: 440)
        .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var oneTapTitle: String {
        if busy && pnvsReady { return "正在拉起…" }
        return pnvsReady ? "本机号码一键登录" : "本机号码一键登录（暂不可用）"
    }

    private var smsForm: some View {
        VStack(alignment: .leading, spacing: 16) {
            SoftField(label: "手机号", text: $phone, placeholder: "请输入手机号", keyboard: .phonePad, limit: 11)
            HStack(alignment: .bottom, spacing: 10) {
                SoftField(label: "验证码", text: $code, keyboard: .numberPad, limit: 6)
                Button(cooldown > 0 ? "\(cooldown)s" : "获取") {
                    continueWithAgreement("send")
                }
                .buttonStyle(LoverTonalButtonStyle())
                .disabled(phone.count != 11 || cooldown > 0 || busy)
                .padding(.bottom, 2)
            }
            Button(busy ? "登录中…" : "登录 / 注册") {
                dismissKeyboard()
                continueWithAgreement("login")
            }
            .buttonStyle(LoverPrimaryButtonStyle())
            .disabled(phone.count != 11 || code.count != 6 || busy)
            .id("auth-login")
            agreementRow
            if let message {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(mood.error)
            }
        }
    }

    private func preparePnvs() async {
        guard LoverPnvsBridge.sdkAvailable() else {
            showSms = true
            pnvsHint = "本机号登录需先放入阿里云号码认证 SDK"
            return
        }
        do {
            let info = try await repository.pnvsSdkInfo()
            privacyURL = info.privacyUrl
            termsURL = info.termsUrl
            guard info.enabled, !info.secretInfo.isEmpty else {
                showSms = true
                pnvsHint = "服务端未开启本机号登录，请检查 PNVS 配置"
                return
            }
            let ok = await once(timeout: 8) { done in
                LoverPnvsBridge.prepare(info.secretInfo) { done($0) }
            }
            pnvsReady = ok == true
            if ok != true {
                showSms = true
                pnvsHint = "本机号登录暂不可用，请使用验证码"
            }
        } catch {
            showSms = true
            pnvsHint = "无法获取本机号登录配置，请检查网络与后端"
        }
    }

    private func oneTap() async {
        guard pnvsReady, !busy else { return }
        message = nil
        busy = true
        defer { busy = false }
        let ticket = await once(timeout: 30) { done in
            let base = AppConfig.apiBaseURL
            let privacy = privacyURL.isEmpty
                ? base.appendingPathComponent("legal").appendingPathComponent("privacy").absoluteString
                : privacyURL
            let terms = termsURL.isEmpty
                ? base.appendingPathComponent("legal").appendingPathComponent("terms").absoluteString
                : termsURL
            LoverPnvsBridge.login(withPrivacy: privacy, terms: terms) { token, code in
                done(PnvsTicket(token: token, code: code))
            }
        }
        if ticket?.code == "700000" || ticket?.code == "700001" {
            showSms = true
            return
        }
        guard let token = ticket?.token, !token.isEmpty, ticket?.code == "600000" else {
            showSms = true
            message = "本机号登录失败，请改用验证码"
            return
        }
        do {
            try await repository.loginWithPnvs(token: token)
        } catch {
            showSms = true
            message = (error as? BackendError)?.message ?? "登录失败"
        }
    }

    private var agreementRow: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 2) {
                Button {
                    agreed.toggle()
                    if agreed { message = nil }
                } label: {
                    ZStack {
                        if agreed {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 14, height: 14)
                    .background(agreed ? mood.soft : .clear, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .stroke(agreed ? mood.soft : mood.stone, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                Text("我已阅读并同意")
                    .font(.system(size: 11))
                    .foregroundStyle(mood.stone)
                    .onTapGesture {
                        agreed.toggle()
                        if agreed { message = nil }
                    }
                Button("《用户协议》") { legalPage = .terms }
                    .font(.system(size: 11))
                    .foregroundStyle(mood.soft)
                    .buttonStyle(.plain)
                Text("和")
                    .font(.system(size: 11))
                    .foregroundStyle(mood.stone)
                Button("《隐私政策》") { legalPage = .privacy }
                    .font(.system(size: 11))
                    .foregroundStyle(mood.soft)
                    .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func continueWithAgreement(_ action: String) {
        if agreed {
            runAgreementAction(action)
        } else {
            agreementAction = action
        }
    }

    private func runAgreementAction(_ action: String) {
        if action == "send" {
            Task { await sendCode() }
        } else if action == "login" {
            Task { await login() }
        }
    }

    private var agreementConfirm: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { agreementAction = nil }
            VStack(spacing: 14) {
                Text("请阅读并同意以下条款")
                    .font(.system(size: 20, weight: .semibold, design: .serif))
                    .foregroundStyle(mood.ink)
                    .frame(maxWidth: .infinity)
                HStack(spacing: 0) {
                    Text("继续即表示同意").foregroundStyle(mood.stone)
                    Button("《用户协议》") { legalPage = .terms }
                        .foregroundStyle(mood.soft)
                        .buttonStyle(.plain)
                    Text("和").foregroundStyle(mood.stone)
                    Button("《隐私政策》") { legalPage = .privacy }
                        .foregroundStyle(mood.soft)
                        .buttonStyle(.plain)
                }
                .font(.system(size: 14))
                Button(agreementAction == "send" ? "同意并获取" : "同意并登录") {
                    let action = agreementAction
                    agreed = true
                    agreementAction = nil
                    if let action { runAgreementAction(action) }
                }
                .buttonStyle(LoverPrimaryButtonStyle())
                Button("取消") { agreementAction = nil }
                    .foregroundStyle(mood.stone)
            }
            .padding(22)
            .frame(maxWidth: 320)
            .background(mood.background, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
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

    private func once<T: Sendable>(timeout: Double, start: @escaping (@escaping (T) -> Void) -> Void) async -> T? {
        await withCheckedContinuation { continuation in
            let gate = ResumeGate<T>()
            start { value in gate.resume(continuation, returning: value) }
            Task {
                try? await Task.sleep(for: .seconds(timeout))
                gate.resume(continuation, returning: nil)
            }
        }
    }
}

private struct PnvsTicket: Sendable {
    var token: String?
    var code: String?
}

private final class ResumeGate<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func resume(_ continuation: CheckedContinuation<T?, Never>, returning value: T?) {
        lock.lock()
        if done {
            lock.unlock()
            return
        }
        done = true
        lock.unlock()
        continuation.resume(returning: value)
    }
}

private enum LegalPage: String, Identifiable {
    case terms, privacy
    var id: String { rawValue }
    var title: String { self == .terms ? "用户协议" : "隐私政策" }
    var url: URL {
        let folder = AppConfig.apiBaseURL.appendingPathComponent("legal")
        return folder.appendingPathComponent(self == .terms ? "terms" : "privacy")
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
