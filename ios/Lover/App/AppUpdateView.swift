import SwiftUI

/// iOS 不能在应用内安装，发现新版本后打开后台填写的 App Store 或 TestFlight 链接。
struct AppUpdateHost: View {
    @Environment(AppRepository.self) private var repository
    @Environment(\.openURL) private var openURL
    @Environment(\.mood) private var mood

    @State private var offer: AppVersionCheck?
    @State private var dismissedCode = -1

    private var versionCode: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    var body: some View {
        if let offer, offer.update, offer.force || offer.versionCode != dismissedCode {
            ZStack {
                Color.black.opacity(0.28).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    Text("发现新版本")
                        .font(.system(size: 22, weight: .medium, design: .serif))
                        .foregroundStyle(mood.accent)
                    if !offer.versionName.isEmpty {
                        Text(offer.versionName)
                            .font(.system(size: 16))
                            .foregroundStyle(mood.soft)
                            .padding(.top, 6)
                    }
                    if !offer.notes.isEmpty {
                        Text(offer.notes)
                            .font(.system(size: 15))
                            .foregroundStyle(mood.stone)
                            .padding(.top, 12)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack {
                        Spacer()
                        if !offer.force {
                            Button("稍后再说") { dismissedCode = offer.versionCode }
                                .font(.system(size: 16))
                                .foregroundStyle(mood.stone)
                        }
                        Button("去更新") { openStore(offer.storeUrl) }
                            .font(.system(size: 16))
                            .foregroundStyle(mood.soft)
                            .padding(.leading, 8)
                    }
                    .padding(.top, 18)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(mood.background, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .padding(.horizontal, 28)
            }
            .task { await load() }
        } else {
            Color.clear.frame(width: 0, height: 0)
                .task { await load() }
        }
    }

    private func load() async {
        guard offer == nil else { return }
        offer = try? await repository.api.appVersion(platform: "ios", versionCode: versionCode)
    }

    private func openStore(_ url: String) {
        guard let target = URL(string: url), url.hasPrefix("https://") else { return }
        openURL(target)
    }
}
