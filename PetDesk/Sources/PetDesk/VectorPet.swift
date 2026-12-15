import AppKit

/// A pet drawn in code from a `PetSpec`, in the 160×140 art space (top-left origin).
/// Big low-set eyes with two highlights, a muzzle, arms that grow out of the body,
/// soft shading with a rim light, and small motions (ear flicks, a tongue blep, a sleep bubble).
struct VectorPet {
    static let keyboard = CGRect(x: 24, y: 116, width: 112, height: 19)

    let spec: PetSpec
    let p: Pose

    private let body: NSColor, belly: NSColor, inner: NSColor, line: NSColor
    private let shade: NSColor, light: NSColor
    private let isDark: Bool
    /// Hoodie color, or nil without one.
    private let hoodie: NSColor?
    private let trim: NSColor
    private let hx: CGFloat, hy: CGFloat
    private var headSize: CGSize { spec.neck == true ? CGSize(width: 82, height: 68) : CGSize(width: 100, height: 80) }

    init(spec: PetSpec, pose: Pose) {
        self.spec = spec
        self.p = pose
        body = NSColor(hex: spec.body)
        belly = NSColor(hex: spec.belly)
        inner = NSColor(hex: spec.inner)
        line = NSColor(hex: spec.outline)
        let rgb = body.usingColorSpace(.sRGB) ?? body
        isDark = (rgb.redComponent + rgb.greenComponent + rgb.blueComponent) / 3 < 0.3
        shade = isDark ? (body.blended(withFraction: 0.5, of: .black) ?? body)
                       : (body.blended(withFraction: 0.22, of: line) ?? body)
        light = body.blended(withFraction: isDark ? 0.1 : 0.22, of: .white) ?? body
        hoodie = spec.hoodie.map(NSColor.init(hex:))
        trim = spec.hoodieTrim.map(NSColor.init(hex:)) ?? line
        hx = 80
        hy = (spec.neck == true ? 40 : 58) + pose.sleep * 9 + pose.breath * 0.8
    }

    /// 1 baby … 0 adult: a younger pet has a bigger head, bigger eyes and a shorter tail.
    private var youth: CGFloat { spec.childLook == false ? 0 : p.youth }
    /// How much bigger the head of a baby is; the head grows up from the chin.
    static let babyHead: CGFloat = 0.13

    func draw() {
        scaled(around: CGPoint(x: 108, y: 118), by: 1 - 0.3 * youth) { drawTail() }
        drawBody()
        drawNeck()

        // Asleep, the head droops and tilts a little; curious, it tilts to one side; purring, it trembles.
        let tremble = p.purr * 0.006 * CGFloat(sin(p.time * 70))
        withTransform(around: CGPoint(x: hx, y: hy + 38), rotation: p.sleep * 0.07 + p.tilt * 0.14 + tremble) {
            scaled(around: CGPoint(x: hx, y: hy + 38), by: 1 + Self.babyHead * youth) {
                drawEars()
                drawHood()
                drawCheekTufts()
                drawHead()
                drawCowlick()
                drawMuzzle()
                drawFace()
                drawHairBow()
                drawSleepBubble()
            }
        }

        drawCollar()
        drawBowTie()
        drawDrawstrings()
        drawKeyboard()
        drawArms()
    }

    // MARK: - Body & tail

    private func drawTail() {
        switch spec.tail {
        case .long:
            let sway = p.tail * 8
            let tip = CGPoint(x: 140 + sway * 0.4, y: 70 + abs(sway) * 0.3)
            let path = NSBezierPath()
            path.move(to: CGPoint(x: 108, y: 118))
            path.curve(to: tip, controlPoint1: CGPoint(x: 148, y: 120), controlPoint2: CGPoint(x: 136 + sway, y: 90))
            if spec.crookTail == true {
                path.curve(to: CGPoint(x: tip.x - 8 - sway * 0.2, y: tip.y - 5),
                           controlPoint1: CGPoint(x: tip.x + 1, y: tip.y - 8), controlPoint2: CGPoint(x: tip.x - 4, y: tip.y - 9))
            }
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.lineWidth = 13
            line.setStroke(); path.stroke()
            path.lineWidth = 9.5
            body.setStroke(); path.stroke()
        case .puff:
            let c = CGPoint(x: 119, y: 110 + p.tail * 1.5)
            let puff = blob(center: c, radius: 12, bumps: 9, depth: 0.1, phase: p.tail * 0.3)
            fillStroke(puff, belly, line, width: 2.2)
        case .bushy:
            // A big fluffy tail curling up on the right, with a light tip.
            let sway = p.tail * 7
            let tip = CGPoint(x: 142 + sway * 0.5, y: 66 + abs(sway) * 0.3)
            let path = NSBezierPath()
            path.move(to: CGPoint(x: 104, y: 122))
            path.curve(to: tip, controlPoint1: CGPoint(x: 150, y: 128), controlPoint2: CGPoint(x: 150 + sway, y: 92))
            path.lineCapStyle = .round
            path.lineWidth = 25
            line.setStroke(); path.stroke()
            path.lineWidth = 20.5
            body.setStroke(); path.stroke()
            if let rings = spec.tailRings.map(NSColor.init(hex:)) {
                // Dashes along the tail read as rings across it.
                path.lineCapStyle = .butt
                path.setLineDash([6.5, 7.5], count: 2, phase: -9)
                rings.setStroke(); path.stroke()
            }
            if let tipColor = spec.tailTip.map(NSColor.init(hex:)) {
                let r: CGFloat = 11
                let tipDot = NSBezierPath(ovalIn: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2))
                tipColor.setFill(); tipDot.fill()
                // Outline only the outer half, so the tip blends into the tail.
                clipped(to: NSBezierPath(rect: CGRect(x: tip.x - 20, y: tip.y - 20, width: 40, height: 17))) {
                    stroke(tipDot, line, 2.2)
                }
            }
        case .curl:
            // A curled ring on the back, the shiba way.
            let c = CGPoint(x: 120, y: 100 + p.tail * 1.2)
            withTransform(around: c, rotation: p.tail * 0.08) {
                let ring = NSBezierPath(ovalIn: CGRect(x: c.x - 14, y: c.y - 13, width: 28, height: 26))
                fillStroke(ring, body, line, width: 2.4)
                let hole = NSBezierPath(ovalIn: CGRect(x: c.x - 6, y: c.y - 5, width: 11, height: 10))
                fillStroke(hole, belly, line.withAlphaComponent(0.6), width: 1.6)
                let swirl = NSBezierPath()
                swirl.appendArc(withCenter: c, radius: 9.5, startAngle: 200, endAngle: 20, clockwise: false)
                stroke(swirl, belly.withAlphaComponent(0.8), 2)
            }
        case .stub:
            fillStroke(NSBezierPath(ovalIn: CGRect(x: 113, y: 112 + p.tail, width: 14, height: 13)), body, line, width: 2.2)
        case .none:
            break
        }
    }

    private func drawBody() {
        if let hoodie { drawHoodieBody(hoodie); return }
        let rect = CGRect(x: 41, y: 80 + p.breath * 0.5, width: 78, height: 58)
        let path = NSBezierPath(ovalIn: rect)
        clipped(to: path) {
            verticalGradient(rect, [light, body, shade], [0, 0.45, 1])
            let bellyRect = CGRect(x: 58, y: 94, width: 44, height: 40)
            clipped(to: NSBezierPath(ovalIn: bellyRect)) {
                verticalGradient(bellyRect, [belly, belly, belly.blended(withFraction: 0.12, of: shade) ?? belly], [0, 0.6, 1])
            }
            // Soft shadow under the head.
            // A light chest on a dark pet (tuxedo) gets a lighter shadow, so it stays white.
            radialShadow(center: CGPoint(x: hx, y: hy + 40), radius: 50, alpha: isDark ? (lightBelly ? 0.12 : 0.6) : 0.4)
        }
        stroke(path, line, 2.4)
    }

    /// The body in a hoodie: soft fabric shading and a scatter of small light dots.
    private func drawHoodieBody(_ cloth: NSColor) {
        let rect = CGRect(x: 38, y: 82 + p.breath * 0.5, width: 84, height: 58)
        let path = NSBezierPath(ovalIn: rect)
        let clothShade = cloth.blended(withFraction: 0.18, of: trim) ?? cloth
        clipped(to: path) {
            verticalGradient(rect, [cloth, cloth, clothShade], [0, 0.5, 1])
            let dot = NSColor.white.withAlphaComponent(0.55)
            for row in 0..<5 {
                for col in 0..<9 {
                    let x = rect.minX + 4 + CGFloat(col) * 10 + (row % 2 == 0 ? 0 : 5)
                    let y = rect.minY + 6 + CGFloat(row) * 9
                    NSBezierPath(ovalIn: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)).fill(with: dot)
                }
            }
            radialShadow(center: CGPoint(x: hx, y: hy + 44), radius: 46, alpha: 0.35)
        }
        stroke(path, line, 2.4)
    }

    /// The hood lies around the neck and frames the chin; drawn under the head.
    private func drawHood() {
        guard let hoodie else { return }
        let outer = NSBezierPath(ovalIn: CGRect(x: hx - 55, y: hy - 4, width: 110, height: 57))
        clipped(to: outer) {
            verticalGradient(outer.bounds, [hoodie, hoodie.blended(withFraction: 0.12, of: trim) ?? hoodie], [0.4, 1])
        }
        stroke(outer, line, 2.4)
        // The lining shows as a warm band along the opening.
        let lining = NSBezierPath(ovalIn: CGRect(x: hx - 50, y: hy - 2, width: 100, height: 49))
        lining.fill(with: trim)
        stroke(lining, line.withAlphaComponent(0.55), 1.4)
    }

    /// A bow tie under the chin; a long-necked pet wears it on the neck.
    private func drawBowTie() {
        guard let color = spec.bowTie.map(NSColor.init(hex:)) else { return }
        let y = spec.neck == true ? hy + 42 : hy + 40 + Self.babyHead * youth * 2
        drawBow(at: CGPoint(x: hx, y: y), size: spec.neck == true ? 8 : 9.5, rotation: p.sway * 0.1, color: color)
    }

    /// A bow on the head by the left ear; it tilts and droops with the head.
    private func drawHairBow() {
        guard let color = spec.hairBow.map(NSColor.init(hex:)) else { return }
        drawBow(at: CGPoint(x: hx - 26, y: hy - 33), size: 11, rotation: -0.4, color: color)
    }

    /// Two rounded loops with a knot in the middle, a fold line in each loop and a small shine.
    private func drawBow(at c: CGPoint, size r: CGFloat, rotation: CGFloat, color: NSColor) {
        withTransform(around: c, rotation: rotation) {
            let fold = color.blended(withFraction: 0.25, of: line) ?? color
            for side in [-1.0, 1.0] as [CGFloat] {
                let loop = NSBezierPath()
                loop.move(to: CGPoint(x: c.x + side * 1.5, y: c.y))
                loop.curve(to: CGPoint(x: c.x + side * r, y: c.y + r * 0.55),
                           controlPoint1: CGPoint(x: c.x + side * r * 0.3, y: c.y - r * 1.15), controlPoint2: CGPoint(x: c.x + side * r * 1.35, y: c.y - r * 0.75))
                loop.curve(to: CGPoint(x: c.x + side * 1.5, y: c.y),
                           controlPoint1: CGPoint(x: c.x + side * r * 0.7, y: c.y + r * 1.05), controlPoint2: CGPoint(x: c.x + side * r * 0.25, y: c.y + r * 0.6))
                loop.close()
                fillStroke(loop, color, line, width: 1.6)
                let crease = NSBezierPath()
                crease.move(to: CGPoint(x: c.x + side * 3, y: c.y))
                crease.line(to: CGPoint(x: c.x + side * r * 0.62, y: c.y - r * 0.12))
                stroke(crease, fold, 1.1)
            }
            let knot = NSBezierPath(roundedRect: CGRect(x: c.x - r * 0.3, y: c.y - r * 0.36, width: r * 0.6, height: r * 0.72),
                                    xRadius: r * 0.22, yRadius: r * 0.22)
            fillStroke(knot, color, line, width: 1.5)
            NSBezierPath(ovalIn: CGRect(x: c.x - r * 0.78, y: c.y - r * 0.38, width: r * 0.32, height: r * 0.22))
                .fill(with: NSColor.white.withAlphaComponent(0.7))
        }
    }

    /// A collar under the chin with a little bell; the bell swings with the paws and trembles with a purr.
    private func drawCollar() {
        guard let color = spec.collar.map(NSColor.init(hex:)), spec.neck != true else { return }
        let y = hy + 37 + Self.babyHead * youth * 2
        let band = NSBezierPath()
        band.move(to: CGPoint(x: hx - 25, y: y - 3))
        band.curve(to: CGPoint(x: hx + 25, y: y - 3), controlPoint1: CGPoint(x: hx - 12, y: y + 5), controlPoint2: CGPoint(x: hx + 12, y: y + 5))
        band.lineCapStyle = .round
        band.lineWidth = 7.5
        line.setStroke(); band.stroke()
        band.lineWidth = 4.5
        color.setStroke(); band.stroke()
        // The bell hangs from the middle of the band and swings around its loop.
        let top = CGPoint(x: hx, y: y + 2.5)
        let swing = (p.leftPaw - p.rightPaw) * 0.35 + p.sway * 0.3 + p.purr * 0.08 * CGFloat(sin(p.time * 60))
        withTransform(around: top, rotation: swing) {
            let r: CGFloat = 4.6
            let c = CGPoint(x: top.x, y: top.y + r + 0.5)
            let gold = NSColor(hex: "#F7C948"), dark = NSColor(hex: "#A8740E")
            let bell = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            clipped(to: bell) {
                verticalGradient(bell.bounds, [NSColor(hex: "#FFE48A"), gold, dark], [0, 0.5, 1])
            }
            stroke(bell, line, 1.4)
            // The slot and the ball at the bottom of the bell.
            let slot = NSBezierPath()
            slot.move(to: CGPoint(x: c.x - r * 0.6, y: c.y + 0.8))
            slot.line(to: CGPoint(x: c.x + r * 0.6, y: c.y + 0.8))
            stroke(slot, dark, 1.1)
            NSBezierPath(ovalIn: CGRect(x: c.x - 1, y: c.y + 1.2, width: 2, height: 2)).fill(with: dark)
            NSBezierPath(ovalIn: CGRect(x: c.x - r * 0.55, y: c.y - r * 0.65, width: 2.2, height: 1.6)).fill(with: NSColor.white.withAlphaComponent(0.85))
        }
    }

    /// Two drawstrings with tips hanging from the hood.
    private func drawDrawstrings() {
        guard hoodie != nil else { return }
        for side in [-1.0, 1.0] as [CGFloat] {
            let top = CGPoint(x: hx + side * 9, y: hy + 47)
            let end = CGPoint(x: hx + side * (10 + p.breath * 0.4), y: hy + 56)
            let string = NSBezierPath()
            string.move(to: top)
            string.curve(to: end, controlPoint1: CGPoint(x: top.x + side * 1.5, y: top.y + 4), controlPoint2: CGPoint(x: end.x - side, y: end.y - 3))
            stroke(string, line, 3)
            stroke(string, NSColor.white, 1.6)
            let tip = NSBezierPath(roundedRect: CGRect(x: end.x - 2, y: end.y - 1, width: 4, height: 5.5), xRadius: 1.8, yRadius: 1.8)
            fillStroke(tip, trim, line, width: 1.3)
        }
    }

    /// Goose: a neck from the body up to the raised head; it bends a little in sleep.
    private func drawNeck() {
        guard spec.neck == true else { return }
        let neck = NSBezierPath()
        let top = hy + 20, bottom: CGFloat = 96
        neck.move(to: CGPoint(x: hx - 15, y: bottom))
        neck.curve(to: CGPoint(x: hx - 13, y: top), controlPoint1: CGPoint(x: hx - 17, y: bottom - 12), controlPoint2: CGPoint(x: hx - 16, y: top + 8))
        neck.line(to: CGPoint(x: hx + 13, y: top))
        neck.curve(to: CGPoint(x: hx + 15, y: bottom), controlPoint1: CGPoint(x: hx + 16, y: top + 8), controlPoint2: CGPoint(x: hx + 17, y: bottom - 12))
        neck.close()
        clipped(to: neck) { verticalGradient(neck.bounds, [body, body.blended(withFraction: 0.08, of: shade) ?? body], [0, 1]) }
        // Outline only the sides, so the neck flows into the body and head.
        for side in [-1.0, 1.0] as [CGFloat] {
            let edge = NSBezierPath()
            edge.move(to: CGPoint(x: hx + side * 15, y: bottom))
            edge.curve(to: CGPoint(x: hx + side * 13, y: top), controlPoint1: CGPoint(x: hx + side * 17, y: bottom - 12), controlPoint2: CGPoint(x: hx + side * 16, y: top + 8))
            stroke(edge, line, 2.4)
        }
    }

    // MARK: - Head

    private var headPath: NSBezierPath {
        // An ellipse that widens at the bottom for chubby cheeks.
        let c = spec.cheeks ?? 0.3
        let rx = headSize.width * (spec.headWidth ?? 1) / 2, ry = headSize.height / 2
        let path = NSBezierPath()
        let steps = 64
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * 2 * .pi
            let low = max(0, sin(a))
            let pt = CGPoint(x: hx + cos(a) * rx * (1 + 0.1 * c * pow(low, 1.2)),
                             y: hy + sin(a) * ry * (1 - 0.05 * c * low))
            if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
        }
        path.close()
        path.lineJoinStyle = .round
        return path
    }

    /// The head outline; a frog's eye bumps or a hamster's cheek pouches join it into one shape.
    private var silhouette: NSBezierPath {
        guard bumps || spec.pouches != nil else { return headPath }
        var shape = headPath.cgPath
        for side in [-1.0, 1.0] as [CGFloat] {
            if bumps { shape = shape.union(CGPath(ellipseIn: bumpRect(side), transform: nil)) }
            if spec.pouches != nil { shape = shape.union(CGPath(ellipseIn: pouchRect(side), transform: nil)) }
        }
        let path = NSBezierPath(cgPath: shape)
        path.lineJoinStyle = .round
        return path
    }

    /// A cheek pouch on the lower side of the head; it puffs up when the pet is happy.
    private func pouchRect(_ side: CGFloat) -> CGRect {
        let puff = 1 + 0.08 * p.happy
        let w = 34 * puff, h = 30 * puff
        let c = CGPoint(x: hx + side * (36 + 2 * p.happy), y: hy + 19)
        return CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
    }

    private func bumpRect(_ side: CGFloat) -> CGRect {
        let c = eyeCenter(side)
        return CGRect(x: c.x - 22, y: c.y - 21.5, width: 44, height: 42)
    }

    private func drawHead() {
        let head = silhouette
        clipped(to: head) {
            // Light from above: lighter forehead, darker jaw, a soft highlight.
            verticalGradient(head.bounds, [light, body, body, shade], [0, 0.35, 0.62, 1])
            NSBezierPath(ovalIn: CGRect(x: hx - 36, y: hy - 35, width: 38, height: 16))
                .fill(with: NSColor.white.withAlphaComponent(isDark ? 0.06 : 0.18))
            if let mask = spec.mask.map(NSColor.init(hex:)) { maskPath.fill(with: mask) }
            if let pouch = spec.pouches.map(NSColor.init(hex:)) {
                for side in [-1.0, 1.0] as [CGFloat] {
                    let rect = pouchRect(side)
                    clipped(to: NSBezierPath(ovalIn: rect)) {
                        verticalGradient(rect, [pouch, pouch, pouch.blended(withFraction: 0.12, of: shade) ?? pouch], [0, 0.55, 1])
                    }
                }
            }
            if let stripes = spec.stripes.map(NSColor.init(hex:)) {
                for i in -1...1 {
                    let x = hx + CGFloat(i) * 8
                    let stripe = NSBezierPath()
                    stripe.move(to: CGPoint(x: x - CGFloat(i) * 1.5, y: hy - 39))
                    stripe.line(to: CGPoint(x: x, y: hy - 27 + abs(CGFloat(i)) * 4))
                    stroke(stripe, stripes, 3.2)
                }
            }
            // Rim light along the top-right edge.
            if let rim = spec.rim {
                NSBezierPath(rect: CGRect(x: hx + 14, y: hy - 60, width: 50, height: 58)).addClip()
                let edge = silhouette
                edge.transform(using: AffineTransform(translationByX: -1.4, byY: 1.4))
                stroke(edge, NSColor(hex: rim).withAlphaComponent(0.55), 1.8)
            }
        }
        stroke(head, line, 2.4)
    }

    /// Raccoon mask: an oval around each eye drooping outward, joined by a bridge over the nose.
    private var maskPath: NSBezierPath {
        var shape = CGPath(rect: CGRect(x: hx - 9, y: hy - 1, width: 18, height: 11), transform: nil)
        for side in [-1.0, 1.0] as [CGFloat] {
            let e = eyeCenter(side)
            var t = CGAffineTransform(translationX: e.x + side * 3, y: e.y + 2).rotated(by: side * 0.28)
            shape = shape.union(CGPath(ellipseIn: CGRect(x: -18, y: -12.5, width: 36, height: 25), transform: &t))
        }
        return NSBezierPath(cgPath: shape)
    }

    /// Ears turn around their base: outward when flattened, a quick flick now and then.
    private func earAngle(_ side: CGFloat) -> CGFloat {
        let perk = p.earPerk
        var angle = perk > 0 ? -perk * 0.08 : -perk * 0.32
        if p.earTwitch * side > 0 { angle += p.earTwitch * side * 0.22 }
        return side * angle
    }

    private func drawEars() {
        for side in [-1.0, 1.0] as [CGFloat] {
            switch spec.ears {
            case .pointy:
                let base = CGPoint(x: hx + side * 30, y: hy - 26)
                let soft = spec.softEars == true
                // Kitten ears: a little smaller and set apart.
                withTransform(around: base, rotation: earAngle(side) + (soft ? side * 0.12 : 0)) {
                scaled(around: base, by: soft ? 0.88 : 1) {
                    let ear = NSBezierPath()
                    ear.move(to: CGPoint(x: hx + side * 47, y: hy - 12))
                    if soft {
                        // The tip is a small round arc instead of a sharp point.
                        ear.curve(to: CGPoint(x: hx + side * 41, y: hy - 53),
                                  controlPoint1: CGPoint(x: hx + side * 46, y: hy - 30), controlPoint2: CGPoint(x: hx + side * 42, y: hy - 45))
                        ear.curve(to: CGPoint(x: hx + side * 33, y: hy - 53),
                                  controlPoint1: CGPoint(x: hx + side * 40, y: hy - 60), controlPoint2: CGPoint(x: hx + side * 36, y: hy - 58))
                        ear.curve(to: CGPoint(x: hx + side * 10, y: hy - 36),
                                  controlPoint1: CGPoint(x: hx + side * 28, y: hy - 48), controlPoint2: CGPoint(x: hx + side * 20, y: hy - 42))
                    } else {
                        ear.curve(to: CGPoint(x: hx + side * 39, y: hy - 58),
                                  controlPoint1: CGPoint(x: hx + side * 46, y: hy - 30), controlPoint2: CGPoint(x: hx + side * 41, y: hy - 48))
                        ear.curve(to: CGPoint(x: hx + side * 10, y: hy - 36),
                                  controlPoint1: CGPoint(x: hx + side * 33, y: hy - 52), controlPoint2: CGPoint(x: hx + side * 20, y: hy - 42))
                    }
                    ear.close()
                    ear.lineJoinStyle = .round
                    fillStroke(ear, body, line, width: 2.4)
                    if let tips = spec.earTips.map(NSColor.init(hex:)) {
                        clipped(to: ear) {
                            NSBezierPath(ovalIn: CGRect(x: hx + side * 39 - 13, y: hy - 68, width: 26, height: 25)).fill(with: tips)
                        }
                        stroke(ear, line, 2.4)
                    }
                    let earIn = NSBezierPath()
                    earIn.move(to: CGPoint(x: hx + side * 38, y: hy - 22))
                    earIn.curve(to: CGPoint(x: hx + side * 37, y: hy - 49),
                                controlPoint1: CGPoint(x: hx + side * 39, y: hy - 32), controlPoint2: CGPoint(x: hx + side * 38, y: hy - 42))
                    earIn.line(to: CGPoint(x: hx + side * 19, y: hy - 33))
                    earIn.close()
                    earIn.lineJoinStyle = .round
                    earIn.fill(with: inner.withAlphaComponent(0.9))
                    // Fur tufts at the base of the ear.
                    for k in 0..<3 {
                        let x0 = hx + side * (24 + CGFloat(k) * 4)
                        let tuft = NSBezierPath()
                        tuft.move(to: CGPoint(x: x0, y: hy - 30 + CGFloat(k)))
                        tuft.line(to: CGPoint(x: x0 + side * 4, y: hy - 40 + CGFloat(k) * 2))
                        stroke(tuft, (spec.rim.map(NSColor.init(hex:)) ?? NSColor.white).withAlphaComponent(0.55), 1.2)
                    }
                }
                }
            case .none:
                break
            case .round:
                let c = CGPoint(x: hx + side * 37, y: hy - 30)
                withTransform(around: CGPoint(x: hx + side * 30, y: hy - 22), rotation: earAngle(side)) {
                    fillStroke(NSBezierPath(ovalIn: CGRect(x: c.x - 16, y: c.y - 16, width: 32, height: 32)), body, line, width: 2.4)
                    NSBezierPath(ovalIn: CGRect(x: c.x - 9 - side * 1.5, y: c.y - 7, width: 18, height: 18)).fill(with: inner)
                }
            case .long:
                let base = CGPoint(x: hx + side * 17, y: hy - 32)
                withTransform(around: base, rotation: earAngle(side) + side * 0.12) {
                    if spec.floppyEar == true && side > 0 {
                        // Upright lower half, the tip folds over to the side.
                        let lower = NSBezierPath(ovalIn: CGRect(x: base.x - 11, y: base.y - 36, width: 22, height: 42))
                        fillStroke(lower, body, line, width: 2.4)
                        NSBezierPath(ovalIn: CGRect(x: base.x - 6, y: base.y - 28, width: 12, height: 30)).fill(with: inner)
                        // The flap starts inside the top of the ear and hangs out to the side.
                        let fold = CGPoint(x: base.x + 1, y: base.y - 30)
                        withTransform(around: fold, rotation: 2.3 + p.tail * 0.05) {
                            let flap = NSBezierPath(ovalIn: CGRect(x: fold.x - 10, y: fold.y - 30, width: 20, height: 40))
                            fillStroke(flap, body, line, width: 2.4)
                            NSBezierPath(ovalIn: CGRect(x: fold.x - 5, y: fold.y - 24, width: 10, height: 20)).fill(with: inner.withAlphaComponent(0.55))
                        }
                        // Cover the join so the fold looks like one ear.
                        NSBezierPath(ovalIn: CGRect(x: base.x - 9.3, y: base.y - 33, width: 18.6, height: 14)).fill(with: body)
                    } else {
                        let ear = NSBezierPath(ovalIn: CGRect(x: base.x - 11, y: base.y - 60, width: 22, height: 66))
                        fillStroke(ear, body, line, width: 2.4)
                        NSBezierPath(ovalIn: CGRect(x: base.x - 6, y: base.y - 50, width: 12, height: 48)).fill(with: inner)
                    }
                }
            }
        }
    }

    private func drawCheekTufts() {
        guard spec.cheekTufts == true else { return }
        for side in [-1.0, 1.0] as [CGFloat] {
            let tuft = NSBezierPath()
            tuft.move(to: CGPoint(x: hx + side * 44, y: hy + 2))
            tuft.line(to: CGPoint(x: hx + side * 57, y: hy + 9))
            tuft.line(to: CGPoint(x: hx + side * 47, y: hy + 13))
            tuft.line(to: CGPoint(x: hx + side * 55, y: hy + 21))
            tuft.line(to: CGPoint(x: hx + side * 42, y: hy + 22))
            tuft.close()
            tuft.lineJoinStyle = .round
            fillStroke(tuft, body, line, width: 2.2)
        }
    }

    // MARK: - Face

    private var bumps: Bool { spec.eyeBumps == true }
    private func eyeCenter(_ side: CGFloat) -> CGPoint {
        if bumps { return CGPoint(x: hx + side * 27, y: hy - 22) }
        if spec.neck == true { return CGPoint(x: hx + side * 16, y: hy + 2) }
        return CGPoint(x: hx + side * 21, y: hy + 7)
    }
    /// Radius of the white eyeball in an eye bump.
    private let ball: CGFloat = 16.5
    private var lightBelly: Bool {
        guard let b = belly.usingColorSpace(.sRGB) else { return false }
        return (b.redComponent + b.greenComponent + b.blueComponent) / 3 > 0.6
    }
    private var lightMuzzle: Bool {
        guard let m = spec.muzzle.map(NSColor.init(hex:))?.usingColorSpace(.sRGB) else { return false }
        return (m.redComponent + m.greenComponent + m.blueComponent) / 3 > 0.6
    }
    private var noseStyle: PetSpec.NoseStyle { spec.nose ?? (spec.ears == .round ? .button : .small) }

    private func drawMuzzle() {
        guard let muzzle = spec.muzzle.map(NSColor.init(hex:)) else { return }
        let k = spec.muzzleSize ?? 1
        if spec.ears == .long {
            for side in [-1.0, 1.0] as [CGFloat] {
                NSBezierPath(ovalIn: CGRect(x: hx + side * 6.5 - 8 * k, y: hy + 17, width: 16 * k, height: 13 * k)).fill(with: muzzle)
            }
            return
        }
        let size = noseStyle == .button ? CGSize(width: 38 * k, height: 26 * k) : CGSize(width: 32 * k, height: 21 * k)
        let rect = CGRect(x: hx - size.width / 2, y: hy + 25 - size.height / 2 + (k - 1) * 6, width: size.width, height: size.height)
        // Clip to the head so a big muzzle follows the jaw line.
        clipped(to: headPath) {
            let patch = NSBezierPath(ovalIn: rect)
            clipped(to: patch) { verticalGradient(rect, [muzzle, muzzle.blended(withFraction: 0.08, of: shade) ?? muzzle], [0.5, 1]) }
        }
    }

    private func drawFace() {
        // Cheeks
        let blushY = bumps ? hy + 9 : hy + 17
        if let custom = spec.blush.map(NSColor.init(hex:)) {
            // Big soft cheeks in the pet's own color.
            for side in [-1.0, 1.0] as [CGFloat] {
                let bx = hx + side * headSize.width * (spec.headWidth ?? 1) * 0.31
                softOval(CGRect(x: bx - 12, y: blushY - 1, width: 24, height: 15), custom, alpha: 0.75 + 0.25 * p.happy)
            }
        } else {
            let blush = NSColor(srgbRed: 1, green: 0.42, blue: 0.55, alpha: (isDark ? 0.3 : 0.24) + 0.4 * p.happy)
            for side in [-1.0, 1.0] as [CGFloat] {
                let bx = hx + side * headSize.width * (spec.headWidth ?? 1) * 0.33
                NSBezierPath(ovalIn: CGRect(x: bx - 9, y: blushY, width: 18, height: 10)).fill(with: blush)
            }
        }
        if let brows = spec.brows.map(NSColor.init(hex:)) {
            for side in [-1.0, 1.0] as [CGFloat] {
                let e = eyeCenter(side)
                NSBezierPath(ovalIn: CGRect(x: e.x + side * 2 - 5, y: e.y - 18 - p.surprise * 3, width: 10, height: 6.5)).fill(with: brows)
            }
        }

        drawWhiskers()
        drawEyes()
        drawNoseAndMouth()
    }

    private func drawWhiskers() {
        // A baby has no whiskers yet.
        guard spec.whiskers == true, youth < 0.75 else { return }
        let color = (spec.rim.map(NSColor.init(hex:)) ?? line).withAlphaComponent(isDark ? 0.75 : 0.45)
        let wiggle = p.blep * 1.5
        for side in [-1.0, 1.0] as [CGFloat] {
            for k in 0..<2 {
                let k = CGFloat(k)
                let w = NSBezierPath()
                w.move(to: CGPoint(x: hx + side * 20, y: hy + 21 + k * 4))
                w.curve(to: CGPoint(x: hx + side * 47, y: hy + 15 + k * 9 - wiggle),
                        controlPoint1: CGPoint(x: hx + side * 30, y: hy + 18 + k * 4),
                        controlPoint2: CGPoint(x: hx + side * 40, y: hy + 15 + k * 7))
                stroke(w, color, 1.1)
            }
        }
    }

    /// A baby's tuft of hair on top of the head: two soft curls; a teen has outgrown it.
    private func drawCowlick() {
        let alpha = min(1, max(0, (youth - 0.6) / 0.3))
        guard alpha > 0.01, !bumps else { return }
        let top = hy - headSize.height / 2 + 2
        let tuft = NSBezierPath()
        tuft.move(to: CGPoint(x: hx - 7, y: top + 5))
        tuft.curve(to: CGPoint(x: hx - 1, y: top - 10), controlPoint1: CGPoint(x: hx - 10, y: top - 4), controlPoint2: CGPoint(x: hx - 7, y: top - 10))
        tuft.curve(to: CGPoint(x: hx + 2, y: top - 2), controlPoint1: CGPoint(x: hx + 3, y: top - 10), controlPoint2: CGPoint(x: hx + 4, y: top - 5))
        tuft.curve(to: CGPoint(x: hx + 9, y: top - 8), controlPoint1: CGPoint(x: hx + 3, y: top - 6), controlPoint2: CGPoint(x: hx + 6, y: top - 9))
        tuft.curve(to: CGPoint(x: hx + 8, y: top + 5), controlPoint1: CGPoint(x: hx + 13, y: top - 6), controlPoint2: CGPoint(x: hx + 12, y: top + 1))
        tuft.close()
        tuft.lineJoinStyle = .round
        tuft.lineWidth = 2.4
        // A light pet gets its own color; a dark one a lighter shade, so the tuft reads.
        (isDark ? light : body).withAlphaComponent(alpha).setFill()
        tuft.fill()
        line.withAlphaComponent(alpha).setStroke()
        tuft.stroke()
    }

    private func drawEyes() {
        // Bigger eyes for a younger pet, centered between the two.
        // Scaling around the point between the eyes also sets bigger eyes a little wider apart.
        scaled(around: CGPoint(x: hx, y: eyeCenter(1).y), by: (1 + 0.14 * youth) * (spec.eyeSize ?? 1)) { drawEyePair() }
    }

    private func drawEyePair() {
        // A slow blink ends in calm closed eyes rather than a heavy-lidded stare.
        let closed = max(p.blink, p.sleep, p.cover > 0.3 ? 1 : 0, p.slowBlink > 0.85 ? 1 : 0)
        let eyeDark = NSColor(hex: "#2B1D18")
        let onMask = spec.mask != nil
        let lineColor = spec.eyes == .cat ? NSColor(hex: spec.iris ?? "#F2D44E") : (isDark || onMask ? NSColor.white : eyeDark)
        let lx = p.look.x, ly = p.look.y
        let wide = 1 + p.surprise * 0.2
        for side in [-1.0, 1.0] as [CGFloat] {
            let e = eyeCenter(side)
            let ex = e.x, ey = e.y
            let eyesShut = (p.squeeze > 0.5 || p.happy > 0.5 || closed > 0.5) && p.cover < 0.3 || closed > 0.5
            if bumps && !eyesShut {
                // White eyeball inside the bump.
                let eyeball = NSBezierPath(ovalIn: CGRect(x: ex - ball, y: ey - ball, width: ball * 2, height: ball * 2))
                eyeball.fill(with: .white)
                // A soft shadow under the upper edge makes the eyeball round.
                clipped(to: eyeball) {
                    NSBezierPath(ovalIn: CGRect(x: ex - ball - 4, y: ey - ball - 9, width: ball * 2 + 8, height: ball + 4))
                        .fill(with: NSColor(hex: "#DCE6EE").withAlphaComponent(0.7))
                    NSBezierPath(ovalIn: CGRect(x: ex - ball, y: ey - ball - 6, width: ball * 2, height: ball * 2))
                        .fill(with: .white)
                }
                stroke(eyeball, line, 2)
            }
            if p.squeeze > 0.5 && p.cover < 0.3 {
                // > <: both chevrons point to the nose.
                let v = NSBezierPath()
                v.move(to: CGPoint(x: ex + side * 6, y: ey - 6))
                v.line(to: CGPoint(x: ex - side * 5, y: ey))
                v.line(to: CGPoint(x: ex + side * 6, y: ey + 6))
                stroke(v, lineColor, 2.8)
                continue
            }
            if p.happy > 0.5 && p.cover < 0.3 {
                // ^ ^
                let arc = NSBezierPath()
                arc.move(to: CGPoint(x: ex - 7.5, y: ey + 3))
                arc.curve(to: CGPoint(x: ex + 7.5, y: ey + 3), controlPoint1: CGPoint(x: ex - 4, y: ey - 8), controlPoint2: CGPoint(x: ex + 4, y: ey - 8))
                stroke(arc, lineColor, 2.8)
                continue
            }
            if closed > 0.5 {
                // Closed: a soft downward curve.
                let arc = NSBezierPath()
                arc.move(to: CGPoint(x: ex - 7.5, y: ey))
                arc.curve(to: CGPoint(x: ex + 7.5, y: ey), controlPoint1: CGPoint(x: ex - 4, y: ey + 6), controlPoint2: CGPoint(x: ex + 4, y: ey + 6))
                stroke(arc, lineColor, 2.6)
                continue
            }
            let open = 1 - closed
            let eyeOval: CGRect
            let pupilCenter: CGPoint
            switch spec.eyes {
            case .cat:
                let h = 23 * open * wide, w = 20 * wide
                eyeOval = CGRect(x: ex - w / 2, y: ey - h / 2, width: w, height: h)
                NSBezierPath(ovalIn: eyeOval).fill(with: NSColor(hex: spec.iris ?? "#F2D44E"))
                // Darker iris edge for depth.
                clipped(to: NSBezierPath(ovalIn: eyeOval)) {
                    stroke(NSBezierPath(ovalIn: eyeOval.insetBy(dx: -1, dy: -1)), NSColor(hex: "#8A6A10").withAlphaComponent(0.6), 3)
                }
                pupilCenter = CGPoint(x: ex + lx * 3, y: ey + ly * 2.4)
                // Big round-ish pupils read as friendly; surprise and a close cursor widen them.
                let ph = (16 + p.dilate * 2) * open, pw = 12.5 + p.surprise * 2 + p.dilate * 4
                NSBezierPath(ovalIn: CGRect(x: pupilCenter.x - pw / 2, y: pupilCenter.y - ph / 2, width: pw, height: ph)).fill(with: NSColor(hex: "#120F16"))
            case .dot where bumps && spec.iris != nil:
                // Big glossy eye: a dark iris that glows warmer toward the bottom, a big highlight and a small one.
                let r = 12 * wide
                pupilCenter = CGPoint(x: ex + lx * 3, y: ey + ly * 2.6)
                eyeOval = CGRect(x: pupilCenter.x - r, y: pupilCenter.y - r * open, width: r * 2, height: r * 2 * open)
                let iris = NSColor(hex: spec.iris!)
                clipped(to: NSBezierPath(ovalIn: eyeOval)) {
                    verticalGradient(eyeOval, [iris.blended(withFraction: 0.4, of: .black) ?? iris, iris,
                                               iris.blended(withFraction: 0.45, of: NSColor(hex: "#7A5A48")) ?? iris], [0, 0.55, 1])
                    // Bottom reflection.
                    NSBezierPath(ovalIn: CGRect(x: pupilCenter.x - r * 0.6, y: pupilCenter.y + r * 0.35, width: r * 1.2, height: r * 0.55))
                        .fill(with: NSColor.white.withAlphaComponent(0.16))
                }
                if open > 0.5 {
                    let c = pupilCenter
                    let big = 8.5 * (1 + p.surprise * 0.15 + p.dilate * 0.12)
                    NSBezierPath(ovalIn: CGRect(x: c.x - 1, y: c.y - 9.5, width: big, height: big)).fill(with: .white)
                    NSBezierPath(ovalIn: CGRect(x: c.x - 7.5, y: c.y + 2.5, width: 4.2, height: 4.2)).fill(with: NSColor.white.withAlphaComponent(0.95))
                    NSBezierPath(ovalIn: CGRect(x: c.x + 4.5, y: c.y + 4, width: 2, height: 2)).fill(with: NSColor.white.withAlphaComponent(0.7))
                }
            case .dot:
                // A close cursor makes the eyes a touch bigger and shinier.
                let h = 17 * open * wide * (1 + 0.07 * p.dilate), w = 14 * wide * (1 + 0.07 * p.dilate)
                pupilCenter = CGPoint(x: ex + lx * 2.2, y: ey + ly * 1.8)
                eyeOval = CGRect(x: pupilCenter.x - w / 2, y: pupilCenter.y - h / 2, width: w, height: h)
                if onMask {
                    // A light rim keeps the dark eye visible on the mask.
                    NSBezierPath(ovalIn: eyeOval.insetBy(dx: -2.6, dy: -2.6)).fill(with: NSColor.white.withAlphaComponent(0.9))
                }
                NSBezierPath(ovalIn: eyeOval).fill(with: eyeDark)
            }
            if open > 0.5 && !(bumps && spec.iris != nil) {
                // Two highlights: big upper-right, small lower-left; a close cursor makes them sparkle.
                let c = pupilCenter
                let big = 5.4 + 1.2 * p.dilate, small = 2.6 + 0.8 * p.dilate
                NSBezierPath(ovalIn: CGRect(x: c.x + 2.9 - big / 2, y: c.y - 3.9 - big / 2, width: big, height: big)).fill(with: .white)
                NSBezierPath(ovalIn: CGRect(x: c.x - 3.1 - small / 2, y: c.y + 3.9 - small / 2, width: small, height: small)).fill(with: NSColor.white.withAlphaComponent(0.85))
                if p.dilate > 0.05 {
                    // A third tiny glint.
                    NSBezierPath(ovalIn: CGRect(x: c.x - 4, y: c.y - 5, width: 1.8, height: 1.8)).fill(with: NSColor.white.withAlphaComponent(0.8 * p.dilate))
                }
            }
            // Upper lid: sly squint at rest, lower while looking down at the keys or typing hard.
            let restSquint = (spec.squint ?? 0) * (1 - p.happy) * (1 - p.surprise)
            // Only the pet's own resting squint: a lid while typing reads as sad or cross.
            let lid = max(restSquint, p.drowsy * 0.45 * (1 - p.surprise), p.slowBlink * 0.82)
            if lid > 0.01 {
                let lidBox = bumps ? CGRect(x: ex - ball, y: ey - ball, width: ball * 2, height: ball * 2) : eyeOval
                let cut = lidBox.minY + lidBox.height * lid
                let lidOval = CGRect(x: lidBox.midX - lidBox.width * 0.9, y: cut - lidBox.height * 1.2,
                                     width: lidBox.width * 1.8, height: lidBox.height * 1.2)
                clipped(to: NSBezierPath(ovalIn: lidBox.insetBy(dx: -0.6, dy: -0.6))) {
                    NSBezierPath(ovalIn: lidOval).fill(with: spec.mask.map(NSColor.init(hex:)) ?? body)
                    stroke(NSBezierPath(ovalIn: lidOval), spec.eyes == .cat ? line : eyeDark, 2)
                }
            }
        }
    }

    private func drawNoseAndMouth() {
        let style = noseStyle
        if style == .beak { drawBeak(); return }
        let noseY = hy + (style == .button ? 18 : 17)
        switch style {
        case .button:
            let nose = NSBezierPath(roundedRect: CGRect(x: hx - 6.5, y: noseY - 3, width: 13, height: 8.5), xRadius: 4.2, yRadius: 4)
            nose.fill(with: NSColor(hex: "#3A2418"))
            NSBezierPath(ovalIn: CGRect(x: hx - 3.5, y: noseY - 1.6, width: 4, height: 2.2)).fill(with: NSColor.white.withAlphaComponent(0.6))
        case .small:
            let nose = NSBezierPath()
            nose.move(to: CGPoint(x: hx - 4.5, y: noseY))
            nose.line(to: CGPoint(x: hx + 4.5, y: noseY))
            nose.line(to: CGPoint(x: hx, y: noseY + 4.5))
            nose.close()
            nose.lineJoinStyle = .round
            nose.lineWidth = 2.2
            let color = spec.earTips != nil ? NSColor(hex: "#3A2418") : inner
            color.setStroke(); nose.stroke()
            nose.fill(with: color)
        case .heart:
            // A little pink heart, a shade darker at the edge.
            let w: CGFloat = 6, top = noseY - 1.5, bottom = noseY + 6
            let heart = NSBezierPath()
            heart.move(to: CGPoint(x: hx, y: top + 2))
            heart.curve(to: CGPoint(x: hx, y: bottom), controlPoint1: CGPoint(x: hx - 2, y: top - 2.5), controlPoint2: CGPoint(x: hx - w * 1.7, y: top + 1.5))
            heart.curve(to: CGPoint(x: hx, y: top + 2), controlPoint1: CGPoint(x: hx + w * 1.7, y: top + 1.5), controlPoint2: CGPoint(x: hx + 2, y: top - 2.5))
            heart.close()
            fillStroke(heart, inner, inner.blended(withFraction: 0.35, of: line) ?? inner, width: 1.2)
            NSBezierPath(ovalIn: CGRect(x: hx - 3.6, y: top + 0.4, width: 2.4, height: 1.6)).fill(with: NSColor.white.withAlphaComponent(0.7))
        case .dots:
            for side in [-1.0, 1.0] as [CGFloat] {
                NSBezierPath(ovalIn: CGRect(x: hx + side * 5 - 1.5, y: hy + 2, width: 3, height: 2.4)).fill(with: line.withAlphaComponent(0.7))
            }
        case .beak, .none:
            break
        }

        let wideMouth = spec.mouth == .wide, smile = spec.mouth == .smile, grin = spec.mouth == .grin
        let my = wideMouth ? hy + 15 : (smile ? hy + 12 : grin ? hy + 13 : hy + (style == .button ? 27 : 23))
        let half: CGFloat = wideMouth ? 22 : grin ? 13 : 7
        // A dark pet with a light muzzle draws its mouth dark, so it reads on the muzzle.
        let mouthColor = isDark ? (lightMuzzle ? NSColor(hex: "#4A4458") : NSColor(hex: "#A49EB8")) : line
        if p.surprise > 0.3 && p.happy < 0.5 {
            // A small "o".
            let o = NSBezierPath(ovalIn: CGRect(x: hx - 3.5, y: my - 1, width: 7, height: 4 + 5 * p.surprise))
            o.fill(with: NSColor(hex: "#7A2A35"))
            stroke(o, mouthColor, 1.4)
        } else if p.happy > 0.5 && p.cover < 0.3 {
            // Open smile with a tongue.
            let open = (wideMouth ? 12 : grin ? 15 : 9) * p.happy
            let mouth = NSBezierPath()
            mouth.move(to: CGPoint(x: hx - half, y: my - 1))
            mouth.curve(to: CGPoint(x: hx + half, y: my - 1), controlPoint1: CGPoint(x: hx - half * 0.85, y: my + open), controlPoint2: CGPoint(x: hx + half * 0.85, y: my + open))
            mouth.close()
            mouth.fill(with: NSColor(hex: "#7A2A35"))
            clipped(to: mouth) {
                let t: CGFloat = grin ? 8 : 5
                NSBezierPath(ovalIn: CGRect(x: hx - t, y: my + open * 0.35, width: t * 2, height: t * 1.6)).fill(with: NSColor(hex: "#FF8FA3"))
                drawTeeth(at: my - 1.5, color: mouthColor)
            }
            stroke(mouth, mouthColor, 1.6)
        } else if grin {
            drawGrin(at: my, color: mouthColor)
        } else {
            if p.blep > 0.01 {
                let tongue = NSBezierPath(roundedRect: CGRect(x: hx - 3, y: my - 1, width: 6, height: 2 + 5 * p.blep), xRadius: 3, yRadius: 3)
                tongue.fill(with: NSColor(hex: "#FF8FA3"))
                stroke(tongue, NSColor(hex: "#C25A6E"), 1)
            }
            let mouth = NSBezierPath()
            if smile {
                // A small calm smile with little dimples at the corners.
                mouth.move(to: CGPoint(x: hx - 7, y: my - 1))
                mouth.curve(to: CGPoint(x: hx + 7, y: my - 1), controlPoint1: CGPoint(x: hx - 4, y: my + 5), controlPoint2: CGPoint(x: hx + 4, y: my + 5))
            } else if wideMouth {
                mouth.move(to: CGPoint(x: hx - half, y: my - 3))
                mouth.curve(to: CGPoint(x: hx + half, y: my - 3), controlPoint1: CGPoint(x: hx - half * 0.5, y: my + 6), controlPoint2: CGPoint(x: hx + half * 0.5, y: my + 6))
            } else {
                mouth.move(to: CGPoint(x: hx - 8, y: my - 1))
                mouth.curve(to: CGPoint(x: hx, y: my - 2), controlPoint1: CGPoint(x: hx - 6, y: my + 3), controlPoint2: CGPoint(x: hx - 1, y: my + 2))
                mouth.curve(to: CGPoint(x: hx + 8, y: my - 1), controlPoint1: CGPoint(x: hx + 1, y: my + 2), controlPoint2: CGPoint(x: hx + 6, y: my + 3))
            }
            stroke(mouth, mouthColor, 1.7)
            // Over the mouth line, hanging from where its two halves meet.
            drawTeeth(at: my - 1.6, color: mouthColor)
        }
    }

    /// Two little front teeth hanging from the middle of the mouth (hamster).
    private func drawTeeth(at top: CGFloat, color: NSColor) {
        guard spec.teeth == true else { return }
        // Square at the top, rounded at the bottom edge.
        let w: CGFloat = 5.6, h: CGFloat = 4.4, r: CGFloat = 1.6
        let teeth = NSBezierPath()
        teeth.move(to: CGPoint(x: hx - w / 2, y: top))
        teeth.line(to: CGPoint(x: hx - w / 2, y: top + h - r))
        teeth.curve(to: CGPoint(x: hx - w / 2 + r, y: top + h), controlPoint1: CGPoint(x: hx - w / 2, y: top + h), controlPoint2: CGPoint(x: hx - w / 2, y: top + h))
        teeth.line(to: CGPoint(x: hx + w / 2 - r, y: top + h))
        teeth.curve(to: CGPoint(x: hx + w / 2, y: top + h - r), controlPoint1: CGPoint(x: hx + w / 2, y: top + h), controlPoint2: CGPoint(x: hx + w / 2, y: top + h))
        teeth.line(to: CGPoint(x: hx + w / 2, y: top))
        teeth.close()
        fillStroke(teeth, .white, color.withAlphaComponent(0.85), width: 1)
        let gap = NSBezierPath()
        gap.move(to: CGPoint(x: hx, y: top + 1))
        gap.line(to: CGPoint(x: hx, y: top + h - 0.6))
        stroke(gap, color.withAlphaComponent(0.6), 0.8)
    }

    /// A cheeky open smile with a tongue; concentrating, the tongue pokes out of one corner.
    private func drawGrin(at my: CGFloat, color: NSColor) {
        let mouth = NSBezierPath()
        mouth.move(to: CGPoint(x: hx - 9, y: my - 1.5))
        mouth.curve(to: CGPoint(x: hx + 9, y: my - 1.5), controlPoint1: CGPoint(x: hx - 8, y: my + 9), controlPoint2: CGPoint(x: hx + 8, y: my + 9))
        mouth.curve(to: CGPoint(x: hx - 9, y: my - 1.5), controlPoint1: CGPoint(x: hx + 4, y: my), controlPoint2: CGPoint(x: hx - 4, y: my))
        mouth.close()
        mouth.fill(with: NSColor(hex: "#6E2430"))
        let pink = NSColor(hex: "#FF8FA3")
        clipped(to: mouth) {
            NSBezierPath(ovalIn: CGRect(x: hx - 5.5, y: my + 2.5, width: 11, height: 8)).fill(with: pink)
        }
        if p.blep > 0.01 {
            let tongue = NSBezierPath(roundedRect: CGRect(x: hx + 1, y: my + 3, width: 7, height: 3 + 6 * p.blep), xRadius: 3.5, yRadius: 3.5)
            withTransform(around: CGPoint(x: hx + 4, y: my + 3), rotation: -0.35) {
                fillStroke(tongue, pink, NSColor(hex: "#C25A6E"), width: 1.1)
                let groove = NSBezierPath()
                groove.move(to: CGPoint(x: hx + 4.5, y: my + 5))
                groove.line(to: CGPoint(x: hx + 4.5, y: my + 4 + 4 * p.blep))
                stroke(groove, NSColor(hex: "#C25A6E"), 0.9)
            }
        }
        stroke(mouth, color, 1.8)
        // Little dimples at the corners.
        for side in [-1.0, 1.0] as [CGFloat] {
            let d = NSBezierPath()
            d.move(to: CGPoint(x: hx + side * 8, y: my - 3.5))
            d.curve(to: CGPoint(x: hx + side * 10.5, y: my + 0.5), controlPoint1: CGPoint(x: hx + side * 10, y: my - 3), controlPoint2: CGPoint(x: hx + side * 11, y: my - 1))
            stroke(d, color, 1.5)
        }
    }

    /// Goose: an orange beak in place of the nose and mouth; it opens when happy or surprised.
    private func drawBeak() {
        let orange = NSColor(hex: "#FF9A3C"), dark = NSColor(hex: "#B8571A")
        let open = max(p.happy > 0.5 && p.cover < 0.3 ? 5 : 0, p.surprise * 6) + p.blep * 3
        let top = hy + (spec.neck == true ? 8 : 11)
        // The knob at the base of the beak.
        NSBezierPath(ovalIn: CGRect(x: hx - 6, y: top - 9, width: 12, height: 9)).fill(with: NSColor(hex: "#F07A22"))
        stroke(NSBezierPath(ovalIn: CGRect(x: hx - 6, y: top - 9, width: 12, height: 9)), dark, 1.6)
        let lower = NSBezierPath()
        lower.move(to: CGPoint(x: hx - 11, y: top + 9))
        lower.curve(to: CGPoint(x: hx + 11, y: top + 9), controlPoint1: CGPoint(x: hx - 9, y: top + 17 + open), controlPoint2: CGPoint(x: hx + 9, y: top + 17 + open))
        lower.close()
        fillStroke(lower, orange.blended(withFraction: 0.15, of: dark) ?? orange, dark, width: 1.8)
        if open > 1 {
            NSBezierPath(ovalIn: CGRect(x: hx - 5, y: top + 9, width: 10, height: open * 0.9)).fill(with: NSColor(hex: "#FF8FA3"))
        }
        let upper = NSBezierPath()
        upper.move(to: CGPoint(x: hx - 13, y: top + 9))
        upper.curve(to: CGPoint(x: hx, y: top - 4), controlPoint1: CGPoint(x: hx - 13, y: top), controlPoint2: CGPoint(x: hx - 7, y: top - 4))
        upper.curve(to: CGPoint(x: hx + 13, y: top + 9), controlPoint1: CGPoint(x: hx + 7, y: top - 4), controlPoint2: CGPoint(x: hx + 13, y: top))
        upper.curve(to: CGPoint(x: hx - 13, y: top + 9), controlPoint1: CGPoint(x: hx + 6, y: top + 13), controlPoint2: CGPoint(x: hx - 6, y: top + 13))
        upper.close()
        fillStroke(upper, orange, dark, width: 1.8)
        for side in [-1.0, 1.0] as [CGFloat] {
            NSBezierPath(ovalIn: CGRect(x: hx + side * 4 - 1.2, y: top + 1, width: 2.4, height: 1.8)).fill(with: dark)
        }
    }

    /// A snot bubble that grows and shrinks with breathing in deep sleep.
    private func drawSleepBubble() {
        guard p.sleep > 0.85 else { return }
        let a = (p.sleep - 0.85) / 0.15
        let r = 2.5 + 4.5 * (0.5 + 0.5 * p.breath)
        let c = CGPoint(x: hx + 9 + r * 0.6, y: hy + 20 + r * 0.2)
        let bubble = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        bubble.fill(with: NSColor(hex: "#CFEAFF").withAlphaComponent(0.45 * a))
        stroke(bubble, NSColor(hex: "#8CC8F5").withAlphaComponent(a), 1.2)
        NSBezierPath(ovalIn: CGRect(x: c.x - r * 0.5, y: c.y - r * 0.6, width: r * 0.45, height: r * 0.45))
            .fill(with: NSColor.white.withAlphaComponent(0.9 * a))
    }

    // MARK: - Keyboard & arms

    private func drawKeyboard() {
        let style = spec.keyboard ?? .graphite
        let (base, edge, key, accent): (String, String, String, String)
        switch style {
        case .graphite: (base, edge, key, accent) = ("#2E3038", "#15161B", "#50545F", "#8E7CF0")
        case .wood: (base, edge, key, accent) = ("#B9824C", "#6B3E1C", "#F4E6CC", "#E9A3A8")
        case .pastel: (base, edge, key, accent) = ("#F8D7E2", "#C79AAA", "#FFFFFF", "#A9DDF2")
        case .mint: (base, edge, key, accent) = ("#BFE8D2", "#5E9C7C", "#F4FFF8", "#FFC94D")
        case .cream: (base, edge, key, accent) = ("#F3E3C8", "#A4825A", "#FFFFFF", "#E86A5A")
        case .sky: (base, edge, key, accent) = ("#CFE4F7", "#6F93B5", "#FFFFFF", "#FF9A3C")
        }
        let kb = Self.keyboard
        fillStroke(NSBezierPath(roundedRect: kb, xRadius: 5, yRadius: 5), NSColor(hex: base), NSColor(hex: edge), width: 2)
        // Light top edge.
        NSBezierPath(roundedRect: CGRect(x: kb.minX + 4, y: kb.minY + 1.5, width: kb.width - 8, height: 1.4), xRadius: 0.7, yRadius: 0.7)
            .fill(with: NSColor.white.withAlphaComponent(style == .graphite || style == .wood ? 0.18 : 0.6))
        let keyColor = NSColor(hex: key), accentColor = NSColor(hex: accent)
        for i in 0..<10 {
            let r = CGRect(x: kb.minX + 5 + CGFloat(i) * 10.3, y: kb.minY + 4.5, width: 8.6, height: 5.2)
            NSBezierPath(roundedRect: r, xRadius: 1.4, yRadius: 1.4).fill(with: i == 9 ? accentColor : keyColor)
        }
        let row2: [(CGFloat, CGFloat)] = [(0, 1), (1, 1), (2, 1), (3, 3.1), (6.1, 1), (7.1, 1), (8.1, 1)]
        for (start, width) in row2 {
            let r = CGRect(x: kb.minX + 10 + start * 10.3, y: kb.minY + 11.3, width: width * 10.3 - 1.7, height: 5.2)
            NSBezierPath(roundedRect: r, xRadius: 1.4, yRadius: 1.4).fill(with: keyColor)
        }
    }

    // MARK: - Held file

    /// Where the right paw goes to hold a file out to the cursor.
    private static let offerPaw = CGPoint(x: 139, y: 97)

    /// How far the right paw reaches out with the file: 0 resting … 1 held out (the brain keeps it 0 while the eyes are covered).
    private var reach: CGFloat { p.shelfIcon != nil && p.sign == nil ? ease(p.offer) : 0 }

    /// The file the pet holds in its right paw, in the art space: its center, size and turn.
    /// Resting, it leans against the paw on the keyboard; reaching out, it is lifted up to the cursor with a small bob.
    static func heldFile(_ p: Pose) -> (center: CGPoint, size: CGFloat, rotation: CGFloat) {
        let x = p.shelfIcon != nil ? p.offer : 0
        let o = x * x * (3 - 2 * x)
        let press = p.rightPaw * 3.5 * (1 - o)
        let rest = CGPoint(x: 112, y: 102 + press)
        let out = CGPoint(x: offerPaw.x + 2, y: offerPaw.y - 16 + CGFloat(sin(p.time * 2.4)) * 1.2 * o)
        let center = CGPoint(x: rest.x + (out.x - rest.x) * o, y: rest.y + (out.y - rest.y) * o)
        let size = (28 + 4 * o) * (1 + p.shelfPop * 0.25)
        let rotation = -0.16 + 0.24 * o + CGFloat(sin(p.time * 1.4)) * 0.03
        return (center, size, rotation)
    }

    private func drawHeldFile() {
        guard let icon = p.shelfIcon, p.sign == nil else { return }
        let held = Self.heldFile(p)
        EffectsRenderer.drawHeldFile(icon, count: p.shelfCount, center: held.center, size: held.size, rotation: held.rotation)
    }

    private func drawArms() {
        let c = ease(p.cover)
        let holds = p.shelfIcon != nil && p.sign == nil
        for (side, press) in [(-1.0 as CGFloat, p.leftPaw), (1.0 as CGFloat, p.rightPaw)] {
            let o = side > 0 ? reach : 0
            if spec.wings == true || bumps {
                // A frog hand closes over the file; a wing tip holds it up in front.
                if spec.wings == true {
                    drawWing(side: side, press: press, cover: c, reach: o)
                    if side > 0 && holds { drawHeldFile() }
                } else {
                    if side > 0 && holds { drawHeldFile() }
                    drawFrogArm(side: side, press: press, cover: c, reach: o)
                }
                continue
            }
            // Short arms from the sides of the body; raised to the eyes, the shoulder moves up with them.
            let shoulder = CGPoint(x: 80 + side * 31, y: lerp(104, 97, c) + p.breath * 0.5)
            let restOnKeys = CGPoint(x: 80 + side * 23, y: 117 + press * 3.5)
            let rest = CGPoint(x: lerp(restOnKeys.x, Self.offerPaw.x, o), y: lerp(restOnKeys.y, Self.offerPaw.y, o))
            let eyePos = eyeCenter(side)
            let eye = CGPoint(x: eyePos.x - side, y: eyePos.y + 1)
            let center = CGPoint(x: lerp(rest.x, eye.x, c), y: lerp(rest.y, eye.y, c))

            // A soft arm that narrows from the shoulder to the wrist. Its edge is a fur fold in a darker
            // shade rather than an ink line, so the arm stays part of the body and only the paw stands out.
            let arm = taperedPath(shoulder,
                                  CGPoint(x: shoulder.x + side * lerp(4, 16, c), y: lerp((shoulder.y + center.y) / 2, shoulder.y + 6, c)),
                                  CGPoint(x: center.x + side * lerp(2, 10, c), y: lerp(center.y - 4, center.y + 10, c)),
                                  center, from: 9.5, to: 6.5)
            clipped(to: arm) {
                verticalGradient(arm.bounds, [light, body, body.blended(withFraction: 0.1, of: shade) ?? body], [0, 0.4, 1])
            }
            stroke(arm, fold, 1.7)
            // Blend the shoulder into the body instead of showing a round arm end.
            NSBezierPath(ovalIn: CGRect(x: shoulder.x - 9, y: shoulder.y - 9, width: 18, height: 18)).fill(with: body)
            // The paw closes over the file it holds.
            if side > 0 && holds { drawHeldFile() }

            let w = lerp(23 + press * 3, 30, c) - 3 * o
            let h = lerp(15 - press * 3, 27, c) + 2 * o
            let rect = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
            fillStroke(NSBezierPath(ovalIn: rect), pawColor, line, width: 2.2)
            if c < 0.5 {
                // Toe beans peeking from the top of the paw.
                for i in -1...1 {
                    NSBezierPath(ovalIn: CGRect(x: center.x + CGFloat(i) * 6 - 2, y: center.y - h / 2 + 2.5, width: 4, height: 3))
                        .fill(with: inner.withAlphaComponent(0.85))
                }
            } else {
                // Palm facing the viewer: big pad + three toes.
                let pad = inner.withAlphaComponent((c - 0.5) * 2)
                NSBezierPath(ovalIn: CGRect(x: center.x - 7, y: center.y - 1, width: 14, height: 10)).fill(with: pad)
                for i in -1...1 {
                    let tx = center.x + CGFloat(i) * 7.5
                    let ty = center.y - 8 + abs(CGFloat(i)) * 2
                    NSBezierPath(ovalIn: CGRect(x: tx - 3, y: ty - 3, width: 6, height: 6)).fill(with: pad)
                }
            }
        }
    }

    /// The edge of an arm against the body: the outline color softened toward the fur.
    private var fold: NSColor {
        isDark ? (line.blended(withFraction: 0.35, of: body) ?? line) : (line.blended(withFraction: 0.6, of: body) ?? line)
    }

    /// Paws are a little lighter than the fur, so they read as paws; socks set their own color.
    private var pawColor: NSColor {
        if let socks = spec.socks { return NSColor(hex: socks) }
        return body.blended(withFraction: isDark ? 0.12 : 0.3, of: lightBelly ? belly : .white) ?? body
    }

    /// A closed shape along a cubic curve whose width goes from `from` to `to` (half-widths), with round ends.
    private func taperedPath(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, from w0: CGFloat, to w1: CGFloat) -> NSBezierPath {
        func point(_ t: CGFloat) -> CGPoint {
            let u = 1 - t
            let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
            return CGPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x, y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
        }
        let steps = 24
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let a = point(max(0, t - 0.01)), b = point(min(1, t + 0.01)), m = point(t)
            let len = max(hypot(b.x - a.x, b.y - a.y), 0.0001)
            let n = CGPoint(x: -(b.y - a.y) / len, y: (b.x - a.x) / len)
            // Slightly fuller in the middle, like a forearm.
            let w = lerp(w0, w1, t) * (1 + 0.08 * sin(t * .pi))
            left.append(CGPoint(x: m.x + n.x * w, y: m.y + n.y * w))
            right.append(CGPoint(x: m.x - n.x * w, y: m.y - n.y * w))
        }
        var shape = CGMutablePath()
        shape.move(to: left[0])
        for pt in left.dropFirst() { shape.addLine(to: pt) }
        for pt in right.reversed() { shape.addLine(to: pt) }
        shape.closeSubpath()
        var joined: CGPath = shape
        joined = joined.union(CGPath(ellipseIn: CGRect(x: p0.x - w0, y: p0.y - w0, width: w0 * 2, height: w0 * 2), transform: nil))
        joined = joined.union(CGPath(ellipseIn: CGRect(x: p3.x - w1, y: p3.y - w1, width: w1 * 2, height: w1 * 2), transform: nil))
        let path = NSBezierPath(cgPath: joined)
        path.lineJoinStyle = .round
        return path
    }

    /// Frog: a puffy sleeve (the hoodie's, if any) ending in a cuff, and a little hand
    /// with three spread fingers and round sticky tips. The fingers point at the keys,
    /// and turn up over the eyes for passwords.
    private func drawFrogArm(side: CGFloat, press: CGFloat, cover c: CGFloat, reach o: CGFloat) {
        let sleeve = hoodie ?? body
        let shoulder = CGPoint(x: 80 + side * 29, y: 101 + p.breath * 0.5)
        let rest = CGPoint(x: lerp(80 + side * 25, Self.offerPaw.x, o), y: lerp(112 + press * 3, Self.offerPaw.y + 2, o))
        let eye = eyeCenter(side)
        let wrist = CGPoint(x: lerp(rest.x, eye.x + side * 2, c), y: lerp(rest.y, eye.y + 13, c))
        // At rest the hands tilt a little toward each other; sleeve, cuff and fingers share that angle.
        let tilt: CGFloat = 0.3 * (1 - c)
        let ctrl2 = CGPoint(x: wrist.x + side * lerp(sin(tilt) * 8, 9, c), y: lerp(wrist.y - cos(tilt) * 8, wrist.y + 10, c))

        let arm = NSBezierPath()
        arm.move(to: shoulder)
        arm.curve(to: wrist,
                  controlPoint1: CGPoint(x: shoulder.x + side * lerp(0, 16, c), y: shoulder.y + 4),
                  controlPoint2: ctrl2)
        arm.lineCapStyle = .round
        arm.lineWidth = 17.5
        line.setStroke(); arm.stroke()
        arm.lineWidth = 13.2
        sleeve.setStroke(); arm.stroke()

        // Direction the sleeve points at its end.
        var u = CGPoint(x: wrist.x - ctrl2.x, y: wrist.y - ctrl2.y)
        let len = max(0.001, hypot(u.x, u.y))
        u = CGPoint(x: u.x / len, y: u.y / len)
        if hoodie != nil {
            let cuff = NSBezierPath()
            cuff.move(to: CGPoint(x: wrist.x - u.x * 1.5, y: wrist.y - u.y * 1.5))
            cuff.line(to: CGPoint(x: wrist.x + u.x * 1, y: wrist.y + u.y * 1))
            cuff.lineCapStyle = .round
            cuff.lineWidth = 18.5
            line.setStroke(); cuff.stroke()
            cuff.lineWidth = 14.2
            trim.setStroke(); cuff.stroke()
            // A seam ring on the cuff.
            let seam = NSBezierPath()
            let n = CGPoint(x: -u.y, y: u.x)
            seam.move(to: CGPoint(x: wrist.x - u.x * 0.2 + n.x * 6.5, y: wrist.y - u.y * 0.2 + n.y * 6.5))
            seam.line(to: CGPoint(x: wrist.x - u.x * 0.2 - n.x * 6.5, y: wrist.y - u.y * 0.2 - n.y * 6.5))
            stroke(seam, line.withAlphaComponent(0.35), 1)
        }

        // Fingers turn from the keys (down) through the outside up to the eyes.
        let palm = CGPoint(x: wrist.x + u.x * 5, y: wrist.y + u.y * 5)
        let base = CGFloat.pi / 2 + side * tilt - side * .pi * c
        let spread = lerp(0.72 + press * 0.15, 0.7, c)
        let reach = lerp(11 - press * 1.5, 11.5, c)
        var tips: [CGPoint] = []
        for k in -1...1 {
            let a = base + CGFloat(k) * spread
            let r = reach - (k == 0 ? 0 : 1.8)
            tips.append(CGPoint(x: palm.x + cos(a) * r, y: palm.y + sin(a) * r))
        }
        let palmRect = CGRect(x: palm.x - 8, y: palm.y - 7, width: 16, height: 14)
        func shape(grow g: CGFloat, color: NSColor) {
            color.setFill(); color.setStroke()
            NSBezierPath(ovalIn: palmRect.insetBy(dx: -g, dy: -g)).fill()
            for t in tips {
                let f = NSBezierPath()
                f.move(to: palm)
                f.line(to: t)
                f.lineWidth = 5 + g * 2
                f.lineCapStyle = .round
                f.stroke()
                let tr: CGFloat = 4 + g
                NSBezierPath(ovalIn: CGRect(x: t.x - tr, y: t.y - tr, width: tr * 2, height: tr * 2)).fill()
            }
        }
        shape(grow: 2.1, color: line)
        shape(grow: 0, color: body)
        // Soft top light on the palm and sticky pads on the tips.
        NSBezierPath(ovalIn: CGRect(x: palm.x - 4.5, y: palm.y - 5, width: 7, height: 4)).fill(with: light.withAlphaComponent(0.8))
        for t in tips {
            NSBezierPath(ovalIn: CGRect(x: t.x - 2, y: t.y - 2, width: 4, height: 4)).fill(with: inner)
        }
    }

    /// A folded wing along the side of the body: the tip taps the keys and rises to the eyes for passwords.
    private func drawWing(side: CGFloat, press: CGFloat, cover c: CGFloat, reach o: CGFloat) {
        let base = CGPoint(x: 80 + side * 31, y: 88 + p.breath * 0.5)
        let rest = CGPoint(x: lerp(80 + side * 28, Self.offerPaw.x + 2, o), y: lerp(121 + press * 3, Self.offerPaw.y + 4, o))
        let eye = eyeCenter(side)
        let tip = CGPoint(x: lerp(rest.x, eye.x + side * 2, c), y: lerp(rest.y, eye.y + 4, c))
        let d = CGPoint(x: tip.x - base.x, y: tip.y - base.y)
        let len = max(1, hypot(d.x, d.y))
        var n = CGPoint(x: -d.y / len, y: d.x / len)
        if n.x * side < 0 { n = CGPoint(x: -n.x, y: -n.y) }    // normal points away from the body
        let outer: CGFloat = 12, innerW: CGFloat = 6
        func pt(_ t: CGFloat, _ k: CGFloat) -> CGPoint { CGPoint(x: base.x + d.x * t + n.x * k, y: base.y + d.y * t + n.y * k) }

        let wing = NSBezierPath()
        wing.move(to: base)
        wing.curve(to: tip, controlPoint1: pt(0.25, outer * 1.3), controlPoint2: pt(0.85, outer * 0.9))
        // The inner edge ends in two feather scallops near the tip.
        wing.curve(to: pt(0.8, -innerW * 0.6), controlPoint1: pt(0.98, -innerW * 0.6), controlPoint2: pt(0.9, -innerW))
        wing.curve(to: pt(0.62, -innerW * 0.7), controlPoint1: pt(0.78, -innerW * 1.3), controlPoint2: pt(0.68, -innerW * 1.2))
        wing.curve(to: base, controlPoint1: pt(0.45, -innerW * 1.1), controlPoint2: pt(0.15, -innerW * 0.8))
        wing.close()
        wing.lineJoinStyle = .round
        clipped(to: wing) {
            verticalGradient(wing.bounds, [body, body.blended(withFraction: 0.12, of: shade) ?? body], [0, 1])
        }
        stroke(wing, line, 2.2)
        // Two feather lines.
        for (t, k) in [(0.55 as CGFloat, 3.0 as CGFloat), (0.72, 5.0)] {
            let f = NSBezierPath()
            f.move(to: pt(t, k))
            f.curve(to: pt(t + 0.18, k * 0.2), controlPoint1: pt(t + 0.08, k * 0.9), controlPoint2: pt(t + 0.14, k * 0.5))
            stroke(f, line.withAlphaComponent(0.45), 1.2)
        }
    }

    // MARK: - Helpers

    private func blob(center c: CGPoint, radius r: CGFloat, bumps: Int, depth: CGFloat, phase: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        for i in 0...72 {
            let a = CGFloat(i) / 72 * 2 * .pi
            let rr = r * (1 + depth * abs(sin(a * CGFloat(bumps) / 2 + phase)))
            let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
            if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
        }
        path.close()
        path.lineJoinStyle = .round
        return path
    }

    /// An oval that fades out at its edge (soft cheeks).
    private func softOval(_ rect: CGRect, _ color: NSColor, alpha: CGFloat) {
        guard let cg = NSGraphicsContext.current?.cgContext,
              let c = color.usingColorSpace(.sRGB),
              let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                        colors: [c.withAlphaComponent(alpha).cgColor, c.withAlphaComponent(alpha * 0.8).cgColor,
                                                 c.withAlphaComponent(0).cgColor] as CFArray,
                                        locations: [0, 0.55, 1]) else { return }
        cg.saveGState()
        cg.translateBy(x: rect.midX, y: rect.midY)
        cg.scaleBy(x: 1, y: rect.height / rect.width)
        cg.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: rect.width / 2, options: [])
        cg.restoreGState()
    }

    /// Top-to-bottom gradient filling `rect` (call inside a clip).
    private func verticalGradient(_ rect: CGRect, _ colors: [NSColor], _ locations: [CGFloat]) {
        guard let cg = NSGraphicsContext.current?.cgContext,
              let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                        colors: colors.map { ($0.usingColorSpace(.sRGB) ?? $0).cgColor } as CFArray,
                                        locations: locations) else { return }
        cg.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY),
                              options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// A soft round shadow that fades to nothing at `radius`.
    private func radialShadow(center: CGPoint, radius: CGFloat, alpha: CGFloat) {
        guard let cg = NSGraphicsContext.current?.cgContext,
              let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                        colors: [shade.withAlphaComponent(alpha).cgColor, shade.withAlphaComponent(0).cgColor] as CFArray,
                                        locations: [0, 1]) else { return }
        cg.saveGState()
        cg.translateBy(x: center.x, y: center.y)
        cg.scaleBy(x: 1, y: 0.4)
        cg.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        cg.restoreGState()
    }

    private func fillStroke(_ path: NSBezierPath, _ fill: NSColor, _ strokeColor: NSColor, width: CGFloat) {
        fill.setFill(); path.fill()
        stroke(path, strokeColor, width)
    }

    private func stroke(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke(); path.stroke()
    }

    private func clipped(to path: NSBezierPath, _ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func scaled(around point: CGPoint, by k: CGFloat, _ body: () -> Void) {
        guard abs(k - 1) > 0.001, let cg = NSGraphicsContext.current?.cgContext else { body(); return }
        cg.saveGState()
        cg.translateBy(x: point.x, y: point.y)
        cg.scaleBy(x: k, y: k)
        cg.translateBy(x: -point.x, y: -point.y)
        body()
        cg.restoreGState()
    }

    private func withTransform(around point: CGPoint, rotation: CGFloat, _ body: () -> Void) {
        guard rotation != 0, let cg = NSGraphicsContext.current?.cgContext else { body(); return }
        cg.saveGState()
        cg.translateBy(x: point.x, y: point.y)
        cg.rotate(by: rotation)
        cg.translateBy(x: -point.x, y: -point.y)
        body()
        cg.restoreGState()
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    private func ease(_ t: CGFloat) -> CGFloat { let x = min(max(t, 0), 1); return x * x * (3 - 2 * x) }
}

private extension NSBezierPath {
    func fill(with color: NSColor) { color.setFill(); fill() }
}
