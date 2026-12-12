import AppKit

/// Holiday hats, drawn on the top of the head in canvas coordinates (top-left origin).
enum HatRenderer {
    static func draw(_ hat: Season.Hat, top: CGFloat, time: Double) {
        switch hat {
        case .santa: santa(top: top, time: time)
        case .witch: witch(top: top)
        case .party: party(top: top)
        }
    }

    private static let outline = NSColor(hex: "#2A1A1E")

    private static func fillStroke(_ path: NSBezierPath, _ color: NSColor, width: CGFloat = 2) {
        color.setFill(); path.fill()
        path.lineWidth = width
        path.lineJoinStyle = .round
        outline.setStroke(); path.stroke()
    }

    /// A red cap flopping to the right, a white fur brim and a pompom.
    private static func santa(top: CGFloat, time: Double) {
        let flop = CGFloat(sin(time * 1.5)) * 2
        let cone = NSBezierPath()
        cone.move(to: CGPoint(x: 52, y: top + 8))
        cone.curve(to: CGPoint(x: 112 + flop, y: top - 14), controlPoint1: CGPoint(x: 58, y: top - 26), controlPoint2: CGPoint(x: 96, y: top - 34))
        cone.curve(to: CGPoint(x: 108, y: top + 8), controlPoint1: CGPoint(x: 104, y: top - 6), controlPoint2: CGPoint(x: 104, y: top))
        cone.close()
        fillStroke(cone, NSColor(hex: "#D7263D"))
        // A soft shine along the left side.
        let shine = NSBezierPath()
        shine.move(to: CGPoint(x: 62, y: top + 2))
        shine.curve(to: CGPoint(x: 84, y: top - 20), controlPoint1: CGPoint(x: 64, y: top - 12), controlPoint2: CGPoint(x: 72, y: top - 18))
        shine.lineWidth = 3
        shine.lineCapStyle = .round
        NSColor.white.withAlphaComponent(0.25).setStroke()
        shine.stroke()
        fillStroke(NSBezierPath(roundedRect: CGRect(x: 46, y: top + 2, width: 68, height: 13), xRadius: 6.5, yRadius: 6.5), .white)
        let pom = CGPoint(x: 113 + flop, y: top - 13)
        fillStroke(NSBezierPath(ovalIn: CGRect(x: pom.x - 7, y: pom.y - 7, width: 14, height: 14)), .white)
    }

    /// A tall pointed hat with a wide brim and an orange band, tip bent back.
    private static func witch(top: CGFloat) {
        fillStroke(NSBezierPath(ovalIn: CGRect(x: 36, y: top + 2, width: 88, height: 15)), NSColor(hex: "#3B2A5A"))
        let cone = NSBezierPath()
        cone.move(to: CGPoint(x: 58, y: top + 9))
        cone.curve(to: CGPoint(x: 96, y: top - 46), controlPoint1: CGPoint(x: 64, y: top - 18), controlPoint2: CGPoint(x: 78, y: top - 40))
        cone.curve(to: CGPoint(x: 102, y: top + 9), controlPoint1: CGPoint(x: 88, y: top - 30), controlPoint2: CGPoint(x: 98, y: top - 10))
        cone.close()
        fillStroke(cone, NSColor(hex: "#4A3570"))
        NSGraphicsContext.saveGraphicsState()
        cone.addClip()
        NSColor(hex: "#FF8A3D").setFill()
        CGRect(x: 40, y: top - 2, width: 80, height: 7).fill()
        NSGraphicsContext.restoreGraphicsState()
        let buckle = NSBezierPath(rect: CGRect(x: 76, y: top - 3, width: 8, height: 9))
        buckle.lineWidth = 1.6
        NSColor(hex: "#FFD34D").setStroke()
        buckle.stroke()
    }

    /// A striped cone, tilted, with a pompom.
    private static func party(top: CGFloat) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        cg.translateBy(x: 80, y: top + 6)
        cg.rotate(by: -0.18)
        let cone = NSBezierPath()
        cone.move(to: CGPoint(x: -20, y: 0))
        cone.line(to: CGPoint(x: 0, y: -44))
        cone.line(to: CGPoint(x: 20, y: 0))
        cone.close()
        NSColor(hex: "#5DA9FF").setFill()
        cone.fill()
        NSGraphicsContext.saveGraphicsState()
        cone.addClip()
        NSColor(hex: "#FFC93C").setFill()
        for i in 0..<5 {
            let y = -40 + CGFloat(i) * 10
            let band = NSBezierPath()
            band.move(to: CGPoint(x: -30, y: y + 8))
            band.line(to: CGPoint(x: 30, y: y - 4))
            band.line(to: CGPoint(x: 30, y: y + 1))
            band.line(to: CGPoint(x: -30, y: y + 13))
            band.close()
            band.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        cone.lineWidth = 2
        cone.lineJoinStyle = .round
        outline.setStroke()
        cone.stroke()
        fillStroke(NSBezierPath(ovalIn: CGRect(x: -6.5, y: -51, width: 13, height: 13)), NSColor(hex: "#FF5D82"))
        cg.restoreGState()
    }
}
