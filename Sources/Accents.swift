import AppKit

// Per-gesture decorations use the same clock as the character. Their layers
// are removed together on interruption and never participate in hit testing.
final class Accents {
    enum Mark { case star, heart, sleep }
    struct Cue {
        let mark: Mark, x: CGFloat, y: CGFloat, size: CGFloat
        let start: Int, duration: Int, drift: CGFloat
        let color: NSColor
    }
    private var layers = [(Cue, CAShapeLayer)]()
    private static let mint = NSColor(srgbRed: 0.19, green: 0.84, blue: 0.82, alpha: 1)
    private static let gold = NSColor(srgbRed: 1, green: 0.80, blue: 0.27, alpha: 1)
    private static let pink = NSColor(srgbRed: 1, green: 0.43, blue: 0.60, alpha: 1)

    private static func cues(_ motion: Motion) -> [Cue] {
        switch motion {
        case .celebrate:
            return [(49,185,19,103,gold), (82,220,12,118,mint), (29,210,9,125,mint),
                    (234,230,17,110,gold), (260,217,10,127,mint), (212,244,10,139,gold),
                    (92,207,15,154,gold), (62,195,11,165,mint), (244,213,16,171,gold)]
                .map { x,y,size,start,color in
                    Cue(mark:.star, x:CGFloat(x), y:CGFloat(y), size:CGFloat(size),
                        start:start, duration:49, drift:x<140 ? -6:6, color:color)
                }
        case .doze:
            return (0..<4).map { n in
                Cue(mark:.sleep, x:214, y:208, size:CGFloat(10+n%2*4),
                    start:103+36*n, duration:80, drift:18, color:mint)
            }
        case .pat:
            return [Cue(mark:.heart, x:211, y:216, size:14, start:66, duration:84, drift:10, color:pink),
                    Cue(mark:.heart, x:222, y:208, size:10, start:119, duration:80, drift:9, color:pink)]
        default: return []
        }
    }
    private static func path(_ mark: Mark) -> CGPath {
        let p = CGMutablePath()
        switch mark {
        case .star:
            p.move(to: .init(x:0, y:10))
            for (x,y) in [(8,0),(0,-10),(-8,0),(0,10)] {
                p.addQuadCurve(to:.init(x:x,y:y),control:.zero)
            }
        case .heart:
            p.move(to:.init(x:0,y:-8))
            p.addCurve(to:.init(x:0,y:6),control1:.init(x:-18,y:3),control2:.init(x:-6,y:13))
            p.addCurve(to:.init(x:0,y:-8),control1:.init(x:6,y:13),control2:.init(x:18,y:3))
        case .sleep:
            p.move(to:.init(x:-6,y:8))
            for (x,y) in [(7,8),(7,5),(-2,-5),(7,-5),(7,-9),(-7,-9),(-7,-5),(2,5),(-6,5)] {
                p.addLine(to:.init(x:x,y:y))
            }
        }
        p.closeSubpath()
        return p
    }
    func install(_ motion: Motion, in parent: CALayer) {
        clear()
        for cue in Self.cues(motion) {
            let layer = CAShapeLayer()
            layer.path = Self.path(cue.mark)
            layer.strokeColor = NSColor.white.cgColor
            layer.lineJoin = .round
            layer.lineWidth = 1.6
            layer.fillColor = cue.color.cgColor
            layer.shadowColor = NSColor(srgbRed:0.08,green:0.17,blue:0.25,alpha:1).cgColor
            layer.shadowOffset = .init(width:0,height:-1)
            layer.shadowOpacity = 0.28
            layer.shadowRadius = 1.1
            layer.isHidden = true
            parent.addSublayer(layer)
            layers.append((cue,layer))
        }
    }
    func update(_ tick: Int) {
        guard !layers.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (cue, layer) in layers {
            let u = CGFloat(tick-cue.start)/CGFloat(cue.duration)
            layer.isHidden = !(0..<1).contains(u)
            if layer.isHidden { continue }
            let amount = min(1, 5*u, 3*(1-u))
            let height: CGFloat = cue.mark == .sleep ? 44 : 22
            let scale = cue.size/20 * (0.55+0.45*amount) * (1+0.14*sin(2 * .pi*u))
            layer.opacity = Float(amount)
            layer.position = CGPoint(x:cue.x+cue.drift*u, y:cue.y+height*u)
            let rotation = cue.mark == .star ? 1.5*u : 0.18*cos(2 * .pi*u)
            layer.setAffineTransform(CGAffineTransform(rotationAngle:rotation).scaledBy(x:scale,y:scale))
        }
        CATransaction.commit()
    }
    func clear() {
        for (_, layer) in layers { layer.removeFromSuperlayer() }
        layers.removeAll()
    }
}
