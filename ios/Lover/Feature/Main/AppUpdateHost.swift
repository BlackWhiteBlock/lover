import SwiftUI

struct AppVersionOffer: Decodable {
    var update: Bool = false
    var force: Bool = false
    var versionName: String = ""
    var versionCode: Int = 0
    var notes: String = ""
    var storeUrl: String = ""
}

enum UpdatePrompt {
    static var dismissedCode = -1
}

struct AppUpdateHost: View {
    @Environment(\.mood) private var mood
    @State private var offer: AppVersionOffer?
    @State private var visible = false

    var body: some View {
        Group {
            if visible, let offer {
                ZStack {
                    mood.accent.opacity(0.28).ignoresSafeArea()
                    VStack(alignment: .leading, spacing: 0) {
                        Text("发现新版本")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(mood.accent)
                        Text(offer.versionName)
                            .font(.system(size: 16))
                            .foregroundStyle(mood.soft)
                            .padding(.top, 6)
                        if !offer.notes.isEmpty {
                            Text(offer.notes)
                                .font(.system(size: 15))
                                .foregroundStyle(mood.stone)
                                .lineSpacing(4)
                                .padding(.top, 12)
                        }
                        HStack {
                            Spacer()
                            if !offer.force {
                                Button("稍后再说") {
                                    UpdatePrompt.dismissedCode = offer.versionCode
                                    visible = false
                                }
                                .foregroundStyle(mood.stone)
                            }
                            Button("立即更新") {
                                openStore(offer.storeUrl)
                                if !offer.force { visible = false }
                            }
                            .foregroundStyle(mood.soft)
                        }
                        .padding(.top, 18)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(mood.background, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .padding(.horizontal, 28)
                }
            }
        }
        .task { await check() }
    }

    private func check() async {
        #if DEBUG
        return
        #else
        let code = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
        guard let offer = await Self.fetchOffer(versionCode: code), offer.update else { return }
        if !offer.force && offer.versionCode == UpdatePrompt.dismissedCode { return }
        self.offer = offer
        visible = true
        #endif
    }

    private static func fetchOffer(versionCode: Int) async -> AppVersionOffer? {
        let base = AppConfig.apiBaseURL.absoluteString
        guard let url = URL(string: "\(base)api/app-version?platform=ios&versionCode=\(versionCode)") else { return nil }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return nil }
        return try? JSONDecoder().decode(AppVersionOffer.self, from: data)
    }

    private func openStore(_ raw: String) {
        guard let url = URL(string: raw), raw.hasPrefix("https://") else { return }
        UIApplication.shared.open(url)
    }
}
