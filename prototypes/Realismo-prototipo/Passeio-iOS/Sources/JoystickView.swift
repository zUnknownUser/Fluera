import UIKit
final class JoystickView: UIView {
    private(set) var vector = CGPoint.zero
    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        accessibilityLabel = "Controle de movimento"
        accessibilityHint = "Arraste para caminhar"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) não suportado") }
    override func draw(_ rect: CGRect) {
        let radius = min(bounds.width, bounds.height) * 0.46
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        UIColor.black.withAlphaComponent(0.38).setFill()
        UIBezierPath(ovalIn: CGRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2)).fill()
        UIColor.white.withAlphaComponent(0.75).setStroke()
        let ring = UIBezierPath(ovalIn: CGRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2))
        ring.lineWidth = 1.5
        ring.stroke()
        let knob = CGPoint(x: center.x + vector.x*radius*0.6, y: center.y + vector.y*radius*0.6)
        UIColor.white.withAlphaComponent(0.8).setFill()
        UIBezierPath(ovalIn: CGRect(x: knob.x-19, y: knob.y-19, width: 38, height: 38)).fill()
    }
    private func update(_ point: CGPoint) {
        let radius = max(1, min(bounds.width, bounds.height) * 0.46)
        let dx = (point.x - bounds.midX) / radius
        let dy = (point.y - bounds.midY) / radius
        let scale = max(1, hypot(dx, dy))
        vector = CGPoint(x: dx/scale, y: dy/scale)
        setNeedsDisplay()
    }
    func reset() { vector = .zero; setNeedsDisplay() }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { update(touch.location(in: self)) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { update(touch.location(in: self)) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { reset() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { reset() }
}
