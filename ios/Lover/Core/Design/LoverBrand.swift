import SwiftUI

/// 对齐 `LoverBrand.kt`。矢量 `lover_logo.xml` 本轮用位图 `lover_logo_full` 代替。
struct LoverWordmark: View {
    @Environment(\.mood) private var mood
    var logoSize: CGFloat = 72
    var nameSize: CGFloat = 56
    var showTagline: Bool = true

    var body: some View {
        VStack(spacing: 6) {
            Image("LoverLogo")
                .resizable()
                .scaledToFit()
                .frame(width: logoSize, height: logoSize)
            Text(mood.appName)
                .font(LoverFont.appName(nameSize))
                .foregroundStyle(mood.appNameColor)
            if showTagline {
                Text(mood.tagline)
                    .font(mood.solo ? LoverFont.lato(11, light: true) : .system(size: 11, weight: .medium))
                    .tracking(mood.solo ? 1.4 : 1.2)
                    .foregroundStyle(mood.stone)
            }
        }
    }
}

struct LoverBrandRow: View {
    @Environment(\.mood) private var mood
    var logoSize: CGFloat = 40
    var nameSize: CGFloat = 42

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image("LoverLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: logoSize, height: logoSize)
                Text(mood.appName)
                    .font(LoverFont.appName(nameSize))
                    .foregroundStyle(mood.appNameColor)
            }
            Text(mood.tagline)
                .font(mood.solo ? LoverFont.lato(10, light: true) : .system(size: 10, weight: .medium))
                .tracking(mood.solo ? 1.2 : 2)
                .foregroundStyle(mood.stone.opacity(0.8))
        }
    }
}
