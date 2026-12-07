import SwiftUI
import UIKit

/// 对齐 `OutingEntryBall`：只有圆球接收触摸，松手后吸到左右边缘。
struct OutingEntryBall: UIViewRepresentable {
    @Environment(\.mood) private var mood
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var color: Color
    var glowing: Bool
    var onOpen: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onOpen: onOpen) }

    func makeUIView(context: Context) -> BallCanvas {
        let canvas = BallCanvas()
        canvas.backgroundColor = .clear
        canvas.ball.backgroundColor = UIColor(color)
        canvas.glowColor = UIColor(mood.accent)
        canvas.reduceMotion = reduceMotion
        canvas.isActive = scenePhase == .active
        canvas.onOpen = { context.coordinator.onOpen() }
        canvas.glowing = glowing
        return canvas
    }

    func updateUIView(_ canvas: BallCanvas, context: Context) {
        context.coordinator.onOpen = onOpen
        canvas.ball.backgroundColor = UIColor(color)
        canvas.glowColor = UIColor(mood.accent)
        canvas.reduceMotion = reduceMotion
        canvas.isActive = scenePhase == .active
        canvas.glowing = glowing
        canvas.onOpen = { context.coordinator.onOpen() }
    }

    final class Coordinator {
        var onOpen: () -> Void
        init(onOpen: @escaping () -> Void) { self.onOpen = onOpen }
    }
}

final class BallCanvas: UIView {
    let ball = UIView()
    private let mark = UILabel()
    private let glow = UIView()
    var onOpen: () -> Void = {}
    var glowing = false { didSet { refreshGlow() } }
    var glowColor: UIColor = .clear { didSet { glow.backgroundColor = glowColor } }
    var reduceMotion = false { didSet { refreshGlow() } }
    var isActive = true { didSet { refreshGlow() } }
    private var dragging = false
    private var anchorRight = UserDefaults.standard.object(forKey: "lover.outing.anchorRight") as? Bool ?? true
    private var yFraction = CGFloat(UserDefaults.standard.object(forKey: "lover.outing.yFraction") as? Double ?? 1)

    override init(frame: CGRect) {
        super.init(frame: frame)
        ball.frame = CGRect(x: 16, y: 200, width: 56, height: 56)
        ball.layer.cornerRadius = 28
        ball.layer.shadowColor = UIColor.black.cgColor
        ball.layer.shadowOpacity = 0.16
        ball.layer.shadowRadius = 6
        ball.layer.shadowOffset = CGSize(width: 0, height: 4)
        ball.layer.shadowPath = UIBezierPath(ovalIn: ball.bounds).cgPath
        ball.isAccessibilityElement = true
        ball.accessibilityLabel = "去哪玩"
        ball.accessibilityTraits = .button
        mark.text = "玩"
        mark.textColor = .white
        mark.font = .systemFont(ofSize: 22, weight: .medium)
        mark.textAlignment = .center
        mark.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        ball.addSubview(mark)
        glow.bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        glow.layer.cornerRadius = 28
        glow.backgroundColor = glowColor
        glow.isUserInteractionEnabled = false
        glow.isHidden = true
        addSubview(glow)
        addSubview(ball)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        ball.addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tap))
        tap.require(toFail: pan)
        ball.addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        refreshGlow()
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let local = ball.convert(point, from: self)
        return ball.point(inside: local, with: event)
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let local = ball.convert(point, from: self)
        return ball.point(inside: local, with: event) ? ball : nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !dragging else { return }
        place(animated: false)
    }

    @objc private func tap() { onOpen() }

    private var dragOrigin = CGPoint.zero

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            dragging = true
            refreshGlow()
            // transform 非 identity 时 frame 是未定义的外接矩形，定位一律用 center（对齐安卓 offset 与 graphicsLayer 分离）。
            dragOrigin = ball.center
            ball.layer.shadowRadius = 16
            ball.layer.shadowOpacity = 0.24
            ball.layer.shadowOffset = CGSize(width: 0, height: 8)
            UIView.animate(withDuration: reduceMotion ? 0 : 0.15) {
                self.ball.transform = self.reduceMotion ? .identity : CGAffineTransform(scaleX: 1.12, y: 1.12)
            }
        case .changed:
            let translation = gesture.translation(in: self)
            let limits = limits()
            let x = min(limits.maxX, max(limits.minX, dragOrigin.x - 28 + translation.x))
            let y = min(limits.maxY, max(limits.minY, dragOrigin.y - 28 + translation.y))
            ball.center = CGPoint(x: x + 28, y: y + 28)
            syncGlowFrame()
            let angle = min(8, max(-8, translation.x / 28)) * .pi / 180
            ball.transform = reduceMotion ? .identity : CGAffineTransform(scaleX: 1.12, y: 1.12).rotated(by: angle)
        case .ended, .cancelled, .failed:
            let limits = limits()
            anchorRight = ball.center.x - 28 >= (limits.minX + limits.maxX) / 2
            let span = max(1, limits.maxY - limits.minY)
            yFraction = min(1, max(0, (ball.center.y - 28 - limits.minY) / span))
            UserDefaults.standard.set(anchorRight, forKey: "lover.outing.anchorRight")
            UserDefaults.standard.set(Double(yFraction), forKey: "lover.outing.yFraction")
            dragging = false
            refreshGlow()
            ball.layer.shadowRadius = 6
            ball.layer.shadowOpacity = 0.16
            ball.layer.shadowOffset = CGSize(width: 0, height: 4)
            UIView.animate(withDuration: reduceMotion ? 0 : 0.42, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.4) {
                self.ball.transform = .identity
                self.place(animated: false)
            }
        default:
            break
        }
    }

    private func limits() -> (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat) {
        let edge: CGFloat = 16
        let minX = edge
        let maxX = max(minX, bounds.width - 56 - edge)
        let minY = safeAreaInsets.top + 8
        let maxY = max(minY, bounds.height - 56 - safeAreaInsets.bottom - 108)
        return (minX, maxX, minY, maxY)
    }

    private func place(animated: Bool) {
        let limits = limits()
        let span = max(0, limits.maxY - limits.minY)
        // 用 center 定位：吸边动画期间 transform 正在归位，写 frame 会再次拉伸 bounds。
        ball.center = CGPoint(
            x: (anchorRight ? limits.maxX : limits.minX) + 28,
            y: limits.minY + span * min(1, max(0, yFraction)) + 28
        )
        syncGlowFrame()
        _ = animated
    }

    private func syncGlowFrame() {
        glow.bounds = CGRect(x: 0, y: 0, width: 56, height: 56)
        glow.center = ball.center
        glow.layer.cornerRadius = 28
    }

    private func refreshGlow() {
        let active = glowing && !dragging && isActive && window != nil
        glow.isHidden = !active
        if active && reduceMotion {
            glow.layer.removeAnimation(forKey: "invite")
            glow.transform = CGAffineTransform(scaleX: 1.16, y: 1.16)
            glow.alpha = 0.28
        } else if active {
            glow.transform = .identity
            glow.alpha = 1
            guard glow.layer.animation(forKey: "invite") == nil else { return }
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 1.08
            scale.toValue = 1.54
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.62
            fade.toValue = 0.16
            let group = CAAnimationGroup()
            group.animations = [scale, fade]
            group.duration = 1.4
            group.autoreverses = true
            group.repeatCount = .infinity
            group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            glow.layer.add(group, forKey: "invite")
        } else {
            glow.layer.removeAnimation(forKey: "invite")
        }
    }
}
