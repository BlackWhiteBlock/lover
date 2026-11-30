import SwiftUI

/// 对齐 `SplashScreen.kt` 的遮罩职责。花瓣合心动画用标志淡入代替。
struct SplashView: View {
    var onComplete: () -> Void
    @State private var logoOpacity = 0.0
    @State private var wordOpacity = 0.0
    @State private var wordOffset: CGFloat = 14
    @State private var rootOpacity = 1.0

    var body: some View {
        ZStack {
            Color(hex: 0xFFFCFB)
            RadialGradient(
                colors: [
                    Color(hex: 0xFFE8EC).opacity(0.9),
                    Color(hex: 0xFFF4F5).opacity(0.5),
                    Color(hex: 0xFFFCFB).opacity(0.1),
                ],
                center: .center,
                startRadius: 20,
                endRadius: 420
            )
            VStack(spacing: 16) {
                Image("LoverLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 148, height: 142)
                    .opacity(logoOpacity)
                VStack(spacing: 8) {
                    Text("lover.")
                        .font(LoverFont.appName(60))
                        .foregroundStyle(Color(hex: 0x9F1239).opacity(0.5))
                    Text("TWO HEARTS · ONE WORLD")
                        .font(.system(size: 9, weight: .light))
                        .tracking(4)
                        .foregroundStyle(Color(hex: 0xD6D3D1))
                }
                .opacity(wordOpacity)
                .offset(y: wordOffset)
            }
        }
        .opacity(rootOpacity)
        .ignoresSafeArea()
        .task {
            withAnimation(.easeOut(duration: 0.7)) { logoOpacity = 1 }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.easeOut(duration: 0.6)) {
                wordOpacity = 1
                wordOffset = 0
            }
            try? await Task.sleep(for: .milliseconds(1600))
            withAnimation(.easeOut(duration: 0.45)) { rootOpacity = 0 }
            try? await Task.sleep(for: .milliseconds(450))
            onComplete()
        }
    }
}

struct ThemeRevealOverlay: View {
    var onComplete: () -> Void
    @State private var opacity = 0.0

    var body: some View {
        ZStack {
            Color(hex: 0xE88998).opacity(0.92)
            Text("lover.")
                .font(LoverFont.appName(64))
                .foregroundStyle(.white.opacity(0.9))
        }
        .opacity(opacity)
        .ignoresSafeArea()
        .task {
            withAnimation(.easeIn(duration: 0.35)) { opacity = 1 }
            try? await Task.sleep(for: .milliseconds(900))
            withAnimation(.easeOut(duration: 0.45)) { opacity = 0 }
            try? await Task.sleep(for: .milliseconds(450))
            onComplete()
        }
    }
}
