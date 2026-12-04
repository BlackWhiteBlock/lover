import SwiftUI
import WebKit

struct LegalDocumentPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    let title: String
    let url: URL

    var body: some View {
        NavigationStack {
            LegalWebView(url: url)
                .background(mood.background)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .navigationBarBackButtonHidden(true)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(mood.accent)
                        }
                    }
                }
        }
    }
}

struct FeedbackPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mood) private var mood
    @Environment(AppRepository.self) private var repository
    @Environment(NoticeCenter.self) private var notices
    @Environment(\.openURL) private var openURL
    @State private var name = ""
    @State private var contact = ""
    @State private var message = ""
    @State private var sending = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("如果你有好的想法")
                        .font(.system(size: 28, weight: .semibold, design: .serif))
                        .foregroundStyle(mood.accent)
                    Text("你觉得哪里别扭、缺了什么、或哪一句写得不对，都可以寄过来。")
                        .foregroundStyle(mood.ink)
                        .lineSpacing(4)
                    Text("如果有好的建议，也可以直接发邮件联系我们。")
                        .foregroundStyle(mood.ink)
                        .lineSpacing(4)
                    Button("zhouzhuheyuan@zzhysmart.cn") {
                        if let url = URL(string: "mailto:zhouzhuheyuan@zzhysmart.cn") {
                            openURL(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 16))
                    .foregroundStyle(mood.accent)
                    field(title: "怎么称呼你  选填", text: $name, prompt: "可以不填", limit: 40)
                    field(title: "邮箱或手机  必填", text: $contact, prompt: "用于回复", limit: 80)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("想说的话  必填，最多 1000 字")
                            .font(.footnote)
                            .foregroundStyle(mood.accent)
                        TextField("哪里别扭、缺了什么，或者哪一句写得不对。", text: $message, axis: .vertical)
                            .lineLimit(5...8)
                            .onChange(of: message) { _, value in
                                if value.count > 1000 { message = String(value.prefix(1000)) }
                            }
                            .padding(12)
                            .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text("\(message.count) / 1000")
                            .font(.footnote)
                            .foregroundStyle(mood.stone)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    Button(sending ? "正在寄出" : "寄出") {
                        Task { await send() }
                    }
                    .buttonStyle(LoverPrimaryButtonStyle())
                    .disabled(sending)
                    .padding(.top, 8)
                }
                .padding(24)
            }
            .background(mood.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { dismiss() }
                }
            }
        }
    }

    private func field(title: String, text: Binding<String>, prompt: String, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(mood.accent)
            TextField(prompt, text: text)
                .onChange(of: text.wrappedValue) { _, value in
                    if value.count > limit { text.wrappedValue = String(value.prefix(limit)) }
                }
                .padding(12)
                .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func send() async {
        let trimmedContact = contact.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedContact.isEmpty {
            notices.error("请填写邮箱或手机")
            return
        }
        if trimmedMessage.isEmpty {
            notices.error("请写下想说的话")
            return
        }
        sending = true
        defer { sending = false }
        do {
            try await repository.submitFeedback(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                contact: trimmedContact,
                message: trimmedMessage
            )
            notices.info("已寄出")
            dismiss()
        } catch {
            notices.error((error as? BackendError)?.message ?? "没有寄出，请稍后再试")
        }
    }
}

private struct LegalWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let preferences = WKWebpagePreferences()
        preferences.allowsContentJavaScript = false
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences = preferences
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if webView.url != url {
            webView.load(URLRequest(url: url))
        }
    }
}
