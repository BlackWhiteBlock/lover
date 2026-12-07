import SwiftUI

/// 对齐 `SplashScreen.kt`：两片花瓣在约 6.8 秒内合心，再淡出。
struct SplashView: View {
    var onComplete: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()
    @State private var finished = false

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { context in
                let time = reduceMotion ? 4.8 : max(0, context.date.timeIntervalSince(started))
                scene(time: time, size: proxy.size)
                    .opacity(reduceMotion ? 1 : 1 - progress(time, from: 5.576, duration: 1.224))
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lover")
        .task(id: reduceMotion) {
            guard !finished else { return }
            started = Date()
            // divergence：减少动态效果时展示静态品牌，仍正常结束启动遮罩。
            do { try await Task.sleep(for: .seconds(reduceMotion ? 1.6 : 6.8)) }
            catch { return }
            guard !Task.isCancelled, !finished else { return }
            finished = true
            onComplete()
        }
    }

    private func scene(time: Double, size: CGSize) -> some View {
        let wash = reduceMotion ? 1 : 1.02 - 0.08 * cos(time * .pi / 2.8)
        let word = eased(progress(time, from: 3.55, duration: 1))
        let rotation = UnitCurve.bezier(startControlPoint: .init(x: 0.34, y: 1.56), endControlPoint: .init(x: 0.64, y: 1))
            .value(at: progress(time, from: 2.9, duration: 0.7)) * 15
        return ZStack {
            Color(hex: 0xFFFCFB)
            RadialGradient(stops: [
                .init(color: Color(hex: 0xFFE8EC).opacity(0.9), location: 0),
                .init(color: Color(hex: 0xFFF4F5).opacity(0.5), location: 0.3),
                .init(color: Color(hex: 0xFFFCFB).opacity(0.25), location: 0.58),
                .init(color: .clear, location: 1)
            ], center: UnitPoint(x: 0.5, y: 0.5 - 44 / max(1, size.height)),
               startRadius: 0, endRadius: max(size.width, size.height) * 0.75 * wash)
            VStack(spacing: 16) {
                ZStack(alignment: .top) {
                    impactGlow(progress(time, from: 2.9, duration: 1.1))
                        .offset(y: 42)
                    ripple(eased(progress(time, from: 2.9, duration: 1.5)), maxScale: 2.8, alpha: 0.5)
                        .offset(y: 86)
                    ripple(eased(progress(time, from: 3.04, duration: 1.5)), maxScale: 3.8, alpha: 0.3)
                        .offset(y: 86)
                    ripple(eased(progress(time, from: 3.2, duration: 1.5)), maxScale: 5, alpha: 0.18)
                        .offset(y: 86)
                    petal(x: -140.6 * (1 - approach(time, from: 0.7)),
                          opacity: progress(time, from: 0.6, duration: 0.4), rotation: rotation,
                          scale: pulse(time - 2.9), mirrored: false)
                    petal(x: 140.6 * (1 - approach(time, from: 0.74)),
                          opacity: progress(time, from: 0.64, duration: 0.4), rotation: -rotation,
                          scale: pulse(time - 2.94), mirrored: true)
                }
                .frame(width: 296, height: 142)
                VStack(spacing: 8) {
                    Text("Lover")
                        .font(LoverFont.appName(60))
                        .foregroundStyle(Color(hex: 0x9F1239).opacity(0.5))
                    Text("TWO HEARTS · ONE WORLD")
                        .font(LoverFont.lato(9, light: true))
                        .tracking(4)
                        .foregroundStyle(Color(hex: 0xD6D3D1))
                }
                .opacity(word)
                .offset(y: 14 * (1 - word))
            }
        }
        .frame(width: size.width, height: size.height)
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

    private func ripple(_ progress: Double, maxScale: Double, alpha: Double) -> some View {
        Circle()
            .stroke(Color(hex: 0xFB7185).opacity(alpha), lineWidth: 1.5)
            .frame(width: 56, height: 56)
            .scaleEffect(0.01 + (maxScale - 0.01) * progress)
            .opacity(progress > 0 ? 1 - progress : 0)
    }

    private func impactGlow(_ t: Double) -> some View {
        let scale = t < 0.22 ? 1.4 * t / 0.22 : t < 0.55 ? 1.4 + 0.4 * (t - 0.22) / 0.33 : 1.8 * (1 - t) / 0.45
        let alpha = t < 0.22 ? 0.55 * t / 0.22 : t < 0.55 ? 0.55 - 0.3 * (t - 0.22) / 0.33 : 0.25 * (1 - t) / 0.45
        return Circle()
            .fill(RadialGradient(colors: [Color(hex: 0xFDA4AF).opacity(0.7), Color(hex: 0xFDA4AF).opacity(0.15), .clear], center: .center, startRadius: 0, endRadius: 50))
            .frame(width: 100, height: 100)
            .scaleEffect(max(0, scale))
            .opacity(max(0, alpha))
    }

    private func progress(_ time: Double, from start: Double, duration: Double) -> Double {
        min(1, max(0, (time - start) / duration))
    }

    private func eased(_ value: Double) -> Double {
        UnitCurve.bezier(startControlPoint: .init(x: 0.22, y: 1), endControlPoint: .init(x: 0.36, y: 1)).value(at: value)
    }

    private func approach(_ time: Double, from start: Double) -> Double {
        UnitCurve.bezier(startControlPoint: .init(x: 0.33, y: 0), endControlPoint: .init(x: 0.2, y: 1))
            .value(at: progress(time, from: start, duration: 2.2))
    }

    private func pulse(_ time: Double) -> CGFloat {
        if time <= 0 || time >= 0.9 { return 1 }
        if time < 0.2 { return 1 + 0.22 * time / 0.2 }
        if time < 0.48 { return 1.22 - 0.35 * (time - 0.2) / 0.28 }
        if time < 0.7 { return 0.87 + 0.19 * (time - 0.48) / 0.22 }
        return 1.06 - 0.06 * eased((time - 0.7) / 0.2)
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

/// 对齐安卓绑定仪式：双心汇合、12 颗心粒子、径向铺屏、Logo 与欢迎语。
/// divergence：减少动态效果时静态呈现欢迎页；仍完成一次性展示回调。
struct ThemeRevealOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onFinished: () -> Void
    @State private var started = Date()
    @State private var finished = false

    private static let particles: [(angle: Double, delay: Double, distance: CGFloat, size: CGFloat)] = [
        (-70, 0, 160, 14), (-20, 0.05, 200, 10), (20, 0.02, 190, 16),
        (70, 0.08, 150, 11), (110, 0.04, 180, 13), (160, 0.07, 170, 9),
        (-120, 0.03, 185, 15), (-160, 0.06, 155, 10), (-45, 0.09, 210, 12),
        (45, 0.01, 195, 8), (135, 0.05, 165, 14), (-135, 0.03, 175, 11)
    ]

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion)) { context in
                let time = reduceMotion ? 2.3 : max(0, context.date.timeIntervalSince(started))
                scene(time: time, size: proxy.size)
                    .opacity(reduceMotion ? 1 : 1 - progress(time, from: 2.6, duration: 0.8))
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("欢迎你来到“我们”的空间")
        .task(id: reduceMotion) {
            guard !finished else { return }
            started = Date()
            do { try await Task.sleep(for: .seconds(reduceMotion ? 1.6 : 3.4)) }
            catch { return }
            guard !Task.isCancelled, !finished else { return }
            finished = true
            onFinished()
        }
    }

    private func scene(time: Double, size: CGSize) -> some View {
        let fill = eased(progress(time, from: 1.05, duration: 0.9))
        let diameter = hypot(size.width, size.height) * 1.15
        let heartAlpha = progress(time, from: 0, duration: 0.3) * (1 - progress(time, from: 1.05, duration: 0.25))
        let glow = progress(time, from: 0.9, duration: 0.6)
        return ZStack {
            Color.clear
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0xFFF0F2), Color(hex: 0xFFE4E8), Color(hex: 0xFECDD3), Color(hex: 0xFB7185)], center: .center, startRadius: 0, endRadius: diameter / 2))
                .frame(width: diameter, height: diameter)
                .scaleEffect(fill)
                .opacity(fill)
            if !reduceMotion {
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.95), Color(hex: 0xFB7185).opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 100))
                    .frame(width: 200, height: 200)
                    .scaleEffect(0.4 + glow)
                    .opacity(sin(glow * .pi))
                ForEach(0..<2, id: \.self) { index in
                    let approach = eased(progress(time, from: index == 0 ? 0 : 0.05, duration: 0.9))
                    let distance = size.width * 0.48 * (1 - approach) + 32 * approach
                    Image(systemName: "heart.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(Color(hex: 0xFB7185))
                        .scaleEffect(0.8 + 0.2 * approach + 0.4 * progress(time, from: 0.9, duration: 0.25))
                        .offset(x: index == 0 ? -distance : distance)
                        .opacity(heartAlpha)
                }
                ForEach(Self.particles.indices, id: \.self) { index in
                    particle(index, time: time)
                }
            }
            VStack(spacing: 18) {
                Image("LoverLogo").resizable().scaledToFit().frame(width: 72, height: 72)
                VStack(spacing: 8) {
                    Text("欢迎你来到“我们”的空间 ♡")
                        .font(.system(size: 22, design: .serif))
                        .foregroundStyle(Color(hex: 0xBE185D).opacity(0.88))
                        .multilineTextAlignment(.center)
                    Text("YOU FOUND EACH OTHER")
                        .font(LoverFont.lato(10, light: true))
                        .tracking(3)
                        .foregroundStyle(Color(hex: 0xF43F5E).opacity(0.55))
                }
                .opacity(progress(time, from: 1.35, duration: 0.6))
                .offset(y: reduceMotion ? 0 : 16 * (1 - eased(progress(time, from: 1.35, duration: 0.6))))
            }
            .padding(.horizontal, 28)
            .scaleEffect(reduceMotion ? 1 : 0.8 + 0.2 * eased(progress(time, from: 1.05, duration: 0.9)))
            .opacity(progress(time, from: 1.05, duration: 0.4))
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private func particle(_ index: Int, time: Double) -> some View {
        let item = Self.particles[index]
        let p = progress(time, from: 0.9 + item.delay, duration: 1.2)
        let travel = eased(p)
        let rad = item.angle * .pi / 180
        let colors: [Color] = [Color(hex: 0xFB7185), Color(hex: 0xFDA4AF), Color(hex: 0xF43F5E)]
        return Image(systemName: "heart.fill")
            .font(.system(size: item.size))
            .foregroundStyle(colors[index % colors.count])
            .rotationEffect(.degrees(item.angle + 30 * p))
            .scaleEffect(max(0.2, 1.2 - p))
            .offset(x: cos(rad) * item.distance * travel, y: sin(rad) * item.distance * travel)
            .opacity(min(1, p / 0.15) * min(1, (1 - p) / 0.3))
    }

    private func progress(_ time: Double, from start: Double, duration: Double) -> Double {
        min(1, max(0, (time - start) / duration))
    }

    private func eased(_ value: Double) -> Double { 1 - pow(1 - value, 3) }
}
