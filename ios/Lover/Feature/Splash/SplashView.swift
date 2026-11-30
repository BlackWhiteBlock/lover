import SwiftUI

/// 对齐 `SplashScreen.kt`：两片花瓣在约 6.8 秒内合心，再淡出。
struct SplashView: View {
    var onComplete: () -> Void
    @State private var played = false
    @State private var rootOpacity: Double = 1
    @State private var leftX: CGFloat = -360
    @State private var rightX: CGFloat = 360
    @State private var leftOpacity: Double = 0
    @State private var rightOpacity: Double = 0
    @State private var leftRotate: Double = -20
    @State private var rightRotate: Double = 20
    @State private var leftScale: CGFloat = 1
    @State private var rightScale: CGFloat = 1
    @State private var ripple1: CGFloat = 0
    @State private var ripple2: CGFloat = 0
    @State private var ripple3: CGFloat = 0
    @State private var glow: Double = 0
    @State private var wordOpacity: Double = 0
    @State private var wordY: CGFloat = 30

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0xFFE8EC), Color(hex: 0xFFF4F5)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color(hex: 0xFB7185).opacity(0.22 * glow))
                        .frame(width: 180, height: 180)
                        .blur(radius: 18)
                    ripple(ripple1)
                    ripple(ripple2)
                    ripple(ripple3)
                    petal(x: leftX, opacity: leftOpacity, rotation: leftRotate, scale: leftScale, mirrored: false)
                    petal(x: rightX, opacity: rightOpacity, rotation: rightRotate, scale: rightScale, mirrored: true)
                }
                .frame(height: 220)
                VStack(spacing: 8) {
                    Text("Lover")
                        .font(LoverFont.script(60))
                        .foregroundStyle(Color(hex: 0x9F1239).opacity(0.5))
                    Text("TWO HEARTS · ONE WORLD")
                        .font(.system(size: 9, weight: .medium))
                        .tracking(4)
                        .foregroundStyle(Color(hex: 0xD6D3D1))
                }
                .opacity(wordOpacity)
                .offset(y: wordY)
            }
        }
        .opacity(rootOpacity)
        .task { await play() }
    }

    private func petal(x: CGFloat, opacity: Double, rotation: Double, scale: CGFloat, mirrored: Bool) -> some View {
        HeartPetal()
            .fill(Color(hex: 0xFB7185).opacity(0.45))
            .frame(width: 148, height: 142)
            .scaleEffect(x: mirrored ? -scale : scale, y: scale, anchor: tip)
            .rotationEffect(.degrees(rotation), anchor: tip)
            .opacity(opacity)
            .offset(x: x)
    }

    private var tip: UnitPoint { UnitPoint(x: 0.5, y: 0.875) }

    private func ripple(_ progress: CGFloat) -> some View {
        Circle()
            .stroke(Color(hex: 0xFB7185).opacity(0.35 * (1 - progress)), lineWidth: 1.5)
            .frame(width: 110, height: 110)
            .scaleEffect(0.2 + 2.2 * progress)
    }

    private func play() async {
        guard !played else { return }
        played = true
        let width = UIScreen.main.bounds.width
        leftX = -0.95 * width
        rightX = 0.95 * width
        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                withAnimation(.easeOut(duration: 0.4)) { leftOpacity = 1 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(640))
                withAnimation(.easeOut(duration: 0.4)) { rightOpacity = 1 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                withAnimation(.timingCurve(0.33, 0, 0.2, 1, duration: 2.2)) { leftX = 0 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(740))
                withAnimation(.timingCurve(0.33, 0, 0.2, 1, duration: 2.2)) { rightX = 0 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(2900))
                withAnimation(.timingCurve(0.34, 1.56, 0.64, 1, duration: 0.7)) {
                    leftRotate = 15
                    rightRotate = -15
                }
                await pulseScale(right: false)
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(2940))
                await pulseScale(right: true)
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(2900))
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.5)) { ripple1 = 1 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(3040))
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.5)) { ripple2 = 1 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(3200))
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.5)) { ripple3 = 1 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(2900))
                withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.1)) { glow = 1 }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(3550))
                withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.0)) {
                    wordOpacity = 1
                    wordY = 0
                }
            }
            group.addTask { @MainActor in
                try? await Task.sleep(for: .milliseconds(5576))
                withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 1.224)) { rootOpacity = 0 }
            }
            group.addTask {
                try? await Task.sleep(for: .milliseconds(6800))
            }
        }
        guard !Task.isCancelled else { return }
        onComplete()
    }

    private func pulseScale(right: Bool) async {
        withAnimation(.linear(duration: 0.2)) { setScale(right, 1.22) }
        try? await Task.sleep(for: .milliseconds(200))
        withAnimation(.linear(duration: 0.28)) { setScale(right, 0.87) }
        try? await Task.sleep(for: .milliseconds(280))
        withAnimation(.linear(duration: 0.22)) { setScale(right, 1.06) }
        try? await Task.sleep(for: .milliseconds(220))
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.2)) { setScale(right, 1) }
    }

    private func setScale(_ right: Bool, _ value: CGFloat) {
        if right { rightScale = value } else { leftScale = value }
    }
}

/// 花瓣尖端在 100×96 视图的 (50, 84)，和 `heart_petal.xml` 一致。
struct HeartPetal: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 100
        let sy = rect.height / 96
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: (50 + x) * sx, y: (84 + y) * sy)
        }
        var path = Path()
        path.move(to: point(0, 0))
        path.addCurve(to: point(-34, -38), control1: point(-10, -18), control2: point(-34, -18))
        path.addCurve(to: point(0, -50), control1: point(-34, -58), control2: point(-17, -66))
        path.addCurve(to: point(34, -38), control1: point(17, -66), control2: point(34, -58))
        path.addCurve(to: point(0, 0), control1: point(34, -18), control2: point(10, -18))
        path.closeSubpath()
        return path
    }
}

struct ThemeRevealOverlay: View {
    var body: some View {
        Color(hex: 0xE88998).opacity(0.92).ignoresSafeArea()
    }
}
