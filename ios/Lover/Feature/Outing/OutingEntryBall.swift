import SwiftUI
import UIKit

/// 对齐 `OutingEntryBall`：只有圆球接收触摸，松手后吸到左右边缘。
struct OutingEntryBall: UIViewRepresentable {
    var color: Color
    var showDot: Bool
    var onOpen: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onOpen: onOpen) }

    func makeUIView(context: Context) -> BallCanvas {
        let canvas = BallCanvas()
        canvas.backgroundColor = .clear
        canvas.ball.backgroundColor = UIColor(color)
        canvas.onOpen = { context.coordinator.onOpen() }
        canvas.showDot = showDot
        return canvas
    }

    func updateUIView(_ canvas: BallCanvas, context: Context) {
        canvas.ball.backgroundColor = UIColor(color)
        canvas.showDot = showDot
        canvas.onOpen = { context.coordinator.onOpen() }
    }

    final class Coordinator {
        var onOpen: () -> Void
        init(onOpen: @escaping () -> Void) { self.onOpen = onOpen }
    }
}

final class BallCanvas: UIView {
    let ball = UIView()
    private let icon = UIImageView()
    private let dot = UIView()
    var onOpen: () -> Void = {}
    var showDot = false { didSet { dot.isHidden = !showDot } }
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
        let image = UIImage(systemName: "mappin.and.ellipse", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold))
        icon.image = image
        icon.tintColor = .white
        icon.frame = CGRect(x: 16, y: 16, width: 24, height: 24)
        ball.addSubview(icon)
        dot.frame = CGRect(x: 42, y: 6, width: 8, height: 8)
        dot.layer.cornerRadius = 4
        dot.backgroundColor = UIColor(red: 0xE5 / 255, green: 0x39 / 255, blue: 0x35 / 255, alpha: 1)
        dot.isHidden = true
        ball.addSubview(dot)
        addSubview(ball)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        ball.addGestureRecognizer(pan)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tap))
        tap.require(toFail: pan)
        ball.addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) { nil }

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
            dragOrigin = ball.frame.origin
            UIView.animate(withDuration: 0.15) { self.ball.transform = CGAffineTransform(scaleX: 1.12, y: 1.12) }
        case .changed:
            let translation = gesture.translation(in: self)
            let limits = limits()
            var frame = ball.frame
            frame.origin.x = min(limits.maxX, max(limits.minX, dragOrigin.x + translation.x))
            frame.origin.y = min(limits.maxY, max(limits.minY, dragOrigin.y + translation.y))
            ball.frame = frame
            let angle = min(8, max(-8, translation.x / 28)) * .pi / 180
            ball.transform = CGAffineTransform(scaleX: 1.12, y: 1.12).rotated(by: angle)
        case .ended, .cancelled:
            let limits = limits()
            anchorRight = ball.frame.minX >= (limits.minX + limits.maxX) / 2
            let span = max(1, limits.maxY - limits.minY)
            yFraction = min(1, max(0, (ball.frame.minY - limits.minY) / span))
            UserDefaults.standard.set(anchorRight, forKey: "lover.outing.anchorRight")
            UserDefaults.standard.set(Double(yFraction), forKey: "lover.outing.yFraction")
            dragging = false
            UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.4) {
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
        ball.frame.origin = CGPoint(
            x: anchorRight ? limits.maxX : limits.minX,
            y: limits.minY + span * min(1, max(0, yFraction))
        )
        _ = animated
    }
}
