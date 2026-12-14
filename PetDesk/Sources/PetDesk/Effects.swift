import AppKit

/// A short-lived bit of decoration around the pet: sparks from the keys, confetti, notes, steam…
/// Coordinates are in the pet canvas (160×172, top-left origin) and may go past its edges
/// into the stage margins.
struct Particle {
    enum Kind { case spark, confetti, note, star, steam, bolt, drop }
    var kind: Kind
    var x: CGFloat, y: CGFloat
    var vx: CGFloat = 0, vy: CGFloat = 0
    var born: TimeInterval
    var life: TimeInterval
    var color: NSColor = .white
    var size: CGFloat = 1
    var spin: CGFloat = 0
    var text = ""

    /// Pixels per second², positive pulls down.
    var gravity: CGFloat {
        switch kind {
        case .spark: 520
        case .confetti: 160
        case .note: -30
        case .star: 260
        case .steam: -50
        case .bolt: 0
        case .drop: 420
        }
    }
}

/// Text that floats up and fades: "×100!", "Рекорд!".
struct FloatLabel {
    var text: String
    var x: CGFloat, y: CGFloat
    var born: TimeInterval
    var life: TimeInterval = 1.4
    var color: NSColor
    var size: CGFloat = 13
}

/// What the AI-agent bubble shows this frame.
struct AgentBadge {
    var state: AgentBoard.State
    var count: Int
    var age: TimeInterval      // seconds in this state
    var alpha: CGFloat
}

/// Draws everything that is not the pet itself. Works the same for drawn, pixel and image pets.
enum EffectsRenderer {
    /// The pet's keyboard in canvas coordinates: fire and glow follow it. Set before each scene.
    static var keyboard = CGRect(x: 14, y: 146, width: 132, height: 22)

    static let confettiColors = ["#FF5D82", "#FFC93C", "#4DD4AC", "#5DA9FF", "#B57BFF", "#FF8A3D"].map(NSColor.init(hex:))

    // MARK: - Behind the pet

    static func drawBehind(_ p: Pose) {
        follow(p, anchor: body) {
            if p.form == .shining || p.glow { drawShine(p) }
            if p.flow > 0.01 { drawFlowAura(p) }
            if p.shelfHover > 0.01, let cg = NSGraphicsContext.current?.cgContext {
                // Drop target: a cool glow says "give it to me".
                softDot(cg, center: CGPoint(x: 80, y: 100 - p.hop), radius: 92, color: NSColor(hex: "#5DA9FF"), alpha: 0.35 * p.shelfHover)
            }
        }
        guard p.heat > 0.05 else { return }
        follow(p, anchor: CGPoint(x: 80, y: keyboard.midY)) { drawFlames(p) }
    }

    /// Where overlays are pinned to the pet: above the head, the middle of the body.
    private static let head = CGPoint(x: 110, y: 46), body = CGPoint(x: 80, y: 100)

    /// A smaller (younger) pet is drawn scaled down around the bottom center. Overlays keep their
    /// size but move with it: the anchor point goes where the scaled pet has it.
    static func follow(_ p: Pose, anchor: CGPoint, _ draw: () -> Void) {
        let g = p.growth
        guard abs(g - 1) > 0.001, let cg = NSGraphicsContext.current?.cgContext else { draw(); return }
        cg.saveGState()
        cg.translateBy(x: (anchor.x - 80) * (g - 1), y: (PetRenderer.canvas.height - anchor.y) * (1 - g))
        draw()
        cg.restoreGState()
    }

    // MARK: - Flow

    /// A slow, breathing mint glow and a few motes drifting up around the pet.
    private static func drawFlowAura(_ p: Pose) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let breathe = 0.85 + 0.15 * CGFloat(sin(p.time * 0.9))
        let center = CGPoint(x: 80, y: 96 - p.hop)
        softDot(cg, center: center, radius: 100 * breathe, color: NSColor(hex: "#2FC79A"), alpha: 0.5 * p.flow)
        softDot(cg, center: center, radius: 64, color: NSColor(hex: "#7C6CF2"), alpha: 0.22 * p.flow)
        for i in 0..<7 {
            let seed = hash(Double(i) * 3.7)
            let life = 4.5 + seed * 2
            let phase = CGFloat(((p.time + seed * 10) / life).truncatingRemainder(dividingBy: 1))
            let x = 14 + CGFloat(hash(Double(i) * 9.1)) * 132 + CGFloat(sin(p.time * 0.8 + Double(i))) * 6
            let y = 150 - phase * 130
            let fade = sin(phase * .pi)
            softDot(cg, center: CGPoint(x: x, y: y), radius: 5, color: NSColor(hex: "#2FC79A"), alpha: 0.9 * fade * p.flow)
            softDot(cg, center: CGPoint(x: x, y: y), radius: 2.2, color: .white, alpha: 0.9 * fade * p.flow)
        }
    }

    // MARK: - Rare forms

    /// Shining: a slow, warm halo behind the pet.
    private static func drawShine(_ p: Pose) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        let pulse = 0.8 + 0.2 * CGFloat(sin(p.time * 1.3))
        softDot(cg, center: CGPoint(x: 80, y: 92 - p.hop), radius: 88, color: NSColor(hex: "#FFD34D"), alpha: 0.32 * pulse)
    }

    /// Twinkles around the pet: gold for the shining form, pale blue stars for the night form.
    private static func drawTwinkles(_ p: Pose, form: PetLife.Form) {
        let spots: [CGPoint] = [CGPoint(x: 14, y: 46), CGPoint(x: 148, y: 36), CGPoint(x: 6, y: 112),
                                CGPoint(x: 154, y: 104), CGPoint(x: 34, y: 14), CGPoint(x: 126, y: 6)]
        let color = form == .shining ? NSColor(hex: "#FFD34D") : NSColor(hex: "#BFD3FF")
        for (i, spot) in spots.enumerated() {
            let phase = (p.time * (form == .night ? 0.6 : 0.9) + hash(Double(i)) * 6.28)
            let glow = CGFloat(max(0, sin(phase)))
            guard glow > 0.05 else { continue }
            let size = (form == .night ? 4.5 : 5.5) * (0.6 + glow * 0.5)
            withTransform(at: CGPoint(x: spot.x, y: spot.y - p.hop * 0.3), rotation: CGFloat(phase) * 0.2) {
                starPath(radius: size).fill(with: color.withAlphaComponent(glow * 0.9))
            }
        }
    }

    /// Fire made of soft glowing puffs: each one rises from behind the keyboard, shrinks and cools
    /// from white-yellow to deep red. Overlapping puffs add up into a bright core, like real flames.
    /// Fully determined by time, so it needs no state.
    private static func drawFlames(_ p: Pose) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        let t = p.time
        // Cool red puffs first, hot yellow ones on top: older (higher) puffs are drawn first.
        var puffs: [(phase: CGFloat, draw: () -> Void)] = []
        for i in 0..<64 {
            let seed = Double(i)
            let life = 0.45 + 0.35 * hash(seed * 3.1)
            let phase = CGFloat((t / life + hash(seed)).truncatingRemainder(dividingBy: 1))
            // Most puffs sit where they can be seen: past the body at both ends of the keyboard.
            let u = CGFloat(hash(seed * 7.7))
            let side: CGFloat = i % 3 == 0 ? 0.5 : (i % 3 == 1 ? 0 : 1)
            let kb = keyboard
            let bx = side == 0.5 ? kb.minX + 26 + u * (kb.width - 52) : (side == 0 ? kb.minX + u * 28 : kb.maxX - 28 + u * 28)
            let tall: CGFloat = side == 0.5 ? 0.8 : 1.15
            let rise = (22 + 30 * CGFloat(hash(seed * 5.3))) * p.heat * tall
            let lean = (side == 0.5 ? 0 : (side == 0 ? -3 : 3)) * phase
            let x = bx + lean + CGFloat(sin(t * 7 + seed * 2.3)) * 1.6 * phase
            let y = kb.minY + 6 - phase * rise
            let r = (8 + 5 * CGFloat(hash(seed * 9.1))) * (1 - phase * 0.65) * (0.55 + 0.45 * p.heat)
            let fadeIn = min(1, phase / 0.1)
            let alpha = min(1, p.heat * 1.3) * fadeIn * pow(1 - phase, 0.8) * 0.9
            let color = fireColor(phase)
            puffs.append((phase, { softDot(cg, center: CGPoint(x: x, y: y), radius: r, color: color, alpha: alpha) }))
        }
        for puff in puffs.sorted(by: { $0.phase > $1.phase }) { puff.draw() }
        cg.restoreGState()
    }

    /// Bright sparks drifting up out of the fire, in front of the pet.
    private static func drawEmbers(_ p: Pose) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        cg.setBlendMode(.plusLighter)
        let t = p.time
        for i in 0..<10 {
            let seed = Double(i) + 100
            let life = 1.1 + 0.8 * hash(seed * 1.7)
            let phase = CGFloat((t / life + hash(seed)).truncatingRemainder(dividingBy: 1))
            let u = CGFloat(hash(seed * 4.4))
            let bx = i % 2 == 0 ? keyboard.minX + 4 + u * 26 : keyboard.maxX - 30 + u * 26
            let x = bx + CGFloat(sin(t * 2.3 + seed)) * 5 * phase
            let y = keyboard.minY - phase * (40 + 30 * CGFloat(hash(seed * 2.2))) * p.heat
            let twinkle = 0.6 + 0.4 * CGFloat(sin(t * 23 + seed * 5))
            let alpha = p.heat * (1 - phase) * twinkle
            softDot(cg, center: CGPoint(x: x, y: y), radius: 2.2, color: NSColor(hex: "#FFD27A"), alpha: alpha)
        }
        cg.restoreGState()
    }

    /// White-yellow at the base, orange in the middle, dark red at the tips.
    private static func fireColor(_ phase: CGFloat) -> NSColor {
        let stops: [(CGFloat, NSColor)] = [(0, NSColor(hex: "#FFF4C2")), (0.2, NSColor(hex: "#FFC43D")),
                                           (0.5, NSColor(hex: "#FF7A1F")), (1, NSColor(hex: "#B3201A"))]
        for k in 1..<stops.count where phase <= stops[k].0 {
            let (p0, c0) = stops[k - 1], (p1, c1) = stops[k]
            return c0.blended(withFraction: (phase - p0) / (p1 - p0), of: c1) ?? c1
        }
        return stops.last!.1
    }

    /// A round glow that fades out to its edge.
    private static func softDot(_ cg: CGContext, center: CGPoint, radius: CGFloat, color: NSColor, alpha: CGFloat) {
        guard alpha > 0.01, radius > 0.3,
              let c = color.usingColorSpace(.sRGB),
              let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                        colors: [c.withAlphaComponent(alpha).cgColor,
                                                 c.withAlphaComponent(alpha * 0.7).cgColor,
                                                 c.withAlphaComponent(0).cgColor] as CFArray,
                                        locations: [0, 0.5, 1]) else { return }
        cg.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    /// Stable pseudo-random number in 0..<1 for a seed.
    private static func hash(_ x: Double) -> Double {
        let v = sin(x * 12.9898 + 78.233) * 43758.5453
        return v - v.rounded(.down)
    }

    // MARK: - In front of the pet

    static func drawFront(_ p: Pose) {
        if let ambient = p.ambient { drawAmbient(ambient, pose: p) }
        if p.gift && p.sign == nil { drawGift(p) }
        follow(p, anchor: CGPoint(x: 80, y: keyboard.midY)) {
            if p.heat > 0.05 { drawKeyboardGlow(p); drawEmbers(p) }
            if let age = p.copyAge { drawCopySheet(age: age, pose: p) }
        }
        follow(p, anchor: body) {
            if let form = p.form { drawTwinkles(p, form: form) }
            else if p.glow { drawTwinkles(p, form: .shining) }
            if p.sweat > 0 { drawSweat(p) }
            for particle in p.particles { draw(particle, time: p.time) }
        }
        // Each overlay is pinned by the point that touches the pet: a bubble by its tail.
        follow(p, anchor: CGPoint(x: 40, y: 25)) {
            if let level = p.lowBattery { drawBattery(level: level, time: p.time) }
        }
        follow(p, anchor: head) { if p.comboAlpha > 0 { drawCombo(p) } }
        follow(p, anchor: CGPoint(x: 113, y: 30)) {
            if let badge = p.agent { drawAgentBubble(badge, time: p.time) }
        }
        if let icon = p.shelfIcon, p.sign == nil, !handHoldsShelf { drawShelf(icon, count: p.shelfCount, pose: p) }
        if let sign = p.sign { drawSign(sign, pose: p) }
        follow(p, anchor: CGPoint(x: 45, y: 28)) { if p.hush > 0.01 { drawHush(p) } }
        follow(p, anchor: CGPoint(x: 80, y: 28)) { if let text = p.speech { drawSpeech(text, pose: p) } }
        for label in p.labels { follow(p, anchor: CGPoint(x: label.x, y: label.y)) { draw(label, time: p.time) } }
    }

    /// Hot keys: a faint warm glow over the keyboard.
    private static func drawKeyboardGlow(_ p: Pose) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        cg.setBlendMode(.plusLighter)
        let flicker = 0.85 + 0.15 * CGFloat(sin(p.time * 17))
        NSBezierPath(roundedRect: keyboard, xRadius: 6, yRadius: 6)
            .fill(with: NSColor(hex: "#FF5A1F").withAlphaComponent(p.heat * 0.1 * flicker))
        cg.restoreGState()
    }

    /// "×42" in the top-left corner; pops on every milestone and warms up with speed.
    private static func drawCombo(_ p: Pose) {
        let color: NSColor
        if p.heat < 0.5 {
            color = NSColor.white.blended(withFraction: p.heat * 2, of: NSColor(hex: "#FFD34D")) ?? .white
        } else {
            color = NSColor(hex: "#FFD34D").blended(withFraction: (p.heat - 0.5) * 2, of: NSColor(hex: "#FF7A2F")) ?? .orange
        }
        let size = 16 + p.comboPop * 7
        let attrs: [NSAttributedString.Key: Any] = [
            .font: roundedFont(size, .black),
            .foregroundColor: color.withAlphaComponent(p.comboAlpha),
            .strokeColor: NSColor(hex: "#2A1A12").withAlphaComponent(p.comboAlpha * 0.85),
            .strokeWidth: -4,
        ]
        let text = "×\(p.combo)" as NSString
        let bounds = text.size(withAttributes: attrs)
        let tilt = CGFloat(sin(p.time * 9)) * p.heat * 0.06 + p.comboPop * -0.12
        withTransform(at: CGPoint(x: -6 + bounds.width / 2, y: -20), rotation: tilt) {
            text.draw(at: CGPoint(x: -bounds.width / 2, y: -bounds.height / 2), withAttributes: attrs)
        }
    }

    private static func drawSweat(_ p: Pose) {
        let slide = (1 - p.sweat) * 8
        let c = CGPoint(x: 124, y: 62 + slide)
        drop(center: c, size: 11).fill(with: NSColor(hex: "#8FD3FF").withAlphaComponent(p.sweat))
        NSBezierPath(ovalIn: CGRect(x: c.x - 2.5, y: c.y - 1, width: 2.5, height: 3.5)).fill(with: NSColor.white.withAlphaComponent(p.sweat * 0.9))
    }

    /// Small blinking battery above the left paw when the charge is low.
    private static func drawBattery(level: CGFloat, time: Double) {
        let blink = 0.55 + 0.45 * CGFloat(sin(time * 4))
        let body = CGRect(x: 2, y: 4, width: 22, height: 11)
        let outline = NSBezierPath(roundedRect: body, xRadius: 2.5, yRadius: 2.5)
        NSColor.white.withAlphaComponent(0.9).setFill(); outline.fill()
        outline.lineWidth = 1.6
        NSColor(hex: "#3A3A44").setStroke(); outline.stroke()
        NSBezierPath(roundedRect: CGRect(x: body.maxX, y: body.midY - 2.5, width: 2.5, height: 5), xRadius: 1, yRadius: 1)
            .fill(with: NSColor(hex: "#3A3A44"))
        let fill = CGRect(x: body.minX + 2, y: body.minY + 2, width: max(2, (body.width - 4) * level), height: body.height - 4)
        NSBezierPath(roundedRect: fill, xRadius: 1, yRadius: 1).fill(with: NSColor(hex: "#FF4D5E").withAlphaComponent(blink))
    }

    private static func draw(_ q: Particle, time: Double) {
        guard time >= q.born else { return }
        let age = CGFloat(min(max((time - q.born) / q.life, 0), 1))
        let fade = 1 - age
        switch q.kind {
        case .spark:
            let path = NSBezierPath()
            path.move(to: CGPoint(x: q.x, y: q.y))
            path.line(to: CGPoint(x: q.x - q.vx * 0.035, y: q.y - q.vy * 0.035))
            path.lineCapStyle = .round
            let c = NSColor(hex: "#FFF3A0").blended(withFraction: age * 0.8, of: NSColor(hex: "#FF8A2B")) ?? .orange
            let alpha = min(1, fade * 1.8)
            // A soft halo under a bright core, so sparks read on dark pets too.
            path.lineWidth = 4.5 * q.size
            c.withAlphaComponent(alpha * 0.35).setStroke(); path.stroke()
            path.lineWidth = 2 * q.size
            c.withAlphaComponent(alpha).setStroke(); path.stroke()
        case .confetti:
            withTransform(at: CGPoint(x: q.x, y: q.y), rotation: q.spin * CGFloat(time - q.born)) {
                let flip = abs(CGFloat(cos((time - q.born) * 8 + Double(q.size * 10))))
                NSBezierPath(rect: CGRect(x: -3, y: -2 * flip, width: 6, height: 4 * flip))
                    .fill(with: q.color.withAlphaComponent(min(1, fade * 2)))
            }
        case .note:
            drawText(q, time: time, fade: fade)
        case .star:
            let pop = age < 0.2 ? age / 0.2 : 1
            withTransform(at: CGPoint(x: q.x, y: q.y), rotation: q.spin * CGFloat(time - q.born)) {
                let star = starPath(radius: 5 * q.size * pop)
                star.fill(with: q.color.withAlphaComponent(fade))
            }
        case .steam:
            let r = (4 + age * 7) * q.size
            NSBezierPath(ovalIn: CGRect(x: q.x - r, y: q.y - r, width: r * 2, height: r * 2))
                .fill(with: NSColor.white.withAlphaComponent(0.7 * fade))
        case .bolt:
            let pop = age < 0.15 ? 0.6 + age / 0.15 * 0.6 : (age < 0.3 ? 1.2 - (age - 0.15) / 0.15 * 0.2 : 1)
            let alpha = age > 0.75 ? (1 - age) / 0.25 : 1
            withTransform(at: CGPoint(x: q.x, y: q.y), rotation: CGFloat(sin((time - q.born) * 20)) * 0.06, scale: pop * q.size) {
                let bolt = boltPath()
                bolt.lineJoinStyle = .round
                NSColor(hex: "#FFD23F").withAlphaComponent(alpha).setFill(); bolt.fill()
                bolt.lineWidth = 2
                NSColor(hex: "#7A4A00").withAlphaComponent(alpha).setStroke(); bolt.stroke()
            }
        case .drop:
            drop(center: CGPoint(x: q.x, y: q.y), size: 7 * q.size).fill(with: NSColor(hex: "#8FD3FF").withAlphaComponent(fade))
        }
    }

    /// Notes ("♪") float and wobble.
    private static func drawText(_ q: Particle, time: Double, fade: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: roundedFont(12 * q.size, .heavy),
            .foregroundColor: q.color.withAlphaComponent(min(1, fade * 1.6)),
            .strokeColor: NSColor.white.withAlphaComponent(min(1, fade * 1.6) * 0.9),
            .strokeWidth: -3,
        ]
        let s = q.text as NSString
        let b = s.size(withAttributes: attrs)
        withTransform(at: CGPoint(x: q.x, y: q.y), rotation: CGFloat(sin((time - q.born) * 5)) * 0.25) {
            s.draw(at: CGPoint(x: -b.width / 2, y: -b.height / 2), withAttributes: attrs)
        }
    }

    private static func draw(_ label: FloatLabel, time: Double) {
        let age = CGFloat(min(max((time - label.born) / label.life, 0), 1))
        let pop = age < 0.12 ? 0.5 + age / 0.12 * 0.7 : (age < 0.25 ? 1.2 - (age - 0.12) / 0.13 * 0.2 : 1)
        let alpha = age > 0.7 ? (1 - age) / 0.3 : 1
        let attrs: [NSAttributedString.Key: Any] = [
            .font: roundedFont(label.size, .black),
            .foregroundColor: label.color.withAlphaComponent(alpha),
            .strokeColor: NSColor(hex: "#2A1A12").withAlphaComponent(alpha * 0.85),
            .strokeWidth: -4,
        ]
        let s = label.text as NSString
        let b = s.size(withAttributes: attrs)
        withTransform(at: CGPoint(x: label.x, y: label.y - age * 22), rotation: 0, scale: pop) {
            s.draw(at: CGPoint(x: -b.width / 2, y: -b.height / 2), withAttributes: attrs)
        }
    }

    // MARK: - File shelf

    /// Where the held file sits, in canvas coordinates: on the right end of the keyboard,
    /// moving with the pet's size and hops.
    static func shelfRect(_ p: Pose) -> CGRect {
        let h = PetRenderer.canvas.height, g = p.growth
        if handHoldsShelf {
            // Drawn pets hold the file in the right paw (see `VectorPet.heldFile`).
            let held = VectorPet.heldFile(p)
            let size = held.size + 6
            let cx = 80 + (held.center.x - 80) * g
            let cy = h - (h - (held.center.y + PetRenderer.headroom)) * g - p.hop
            return CGRect(x: cx - size * g / 2, y: cy - size * g / 2, width: size * g, height: size * g)
        }
        let size: CGFloat = 36
        let base = CGRect(x: keyboard.maxX - size + 4, y: keyboard.minY - size + 10, width: size, height: size)
        let x = 80 + (base.minX - 80) * g
        let y = h - (h - base.minY) * g - p.hop
        return CGRect(x: x, y: y, width: size * max(g, 0.85), height: size * max(g, 0.85))
    }

    /// The pet draws the file itself, in its paw (drawn pets); otherwise it sits on the keyboard.
    static var handHoldsShelf = false

    private static func drawShelf(_ icon: NSImage, count: Int, pose p: Pose) {
        let rect = shelfRect(p)
        drawHeldFile(icon, count: count, center: CGPoint(x: rect.midX, y: rect.midY), size: rect.width,
                     rotation: -0.12 + CGFloat(sin(p.time * 1.4)) * 0.03, scale: 1 + p.shelfPop * 0.25)
    }

    /// A file icon with a soft shadow and, for several files, a red count badge.
    static func drawHeldFile(_ icon: NSImage, count: Int, center: CGPoint, size: CGFloat, rotation: CGFloat, scale: CGFloat = 1) {
        withTransform(at: center, rotation: rotation, scale: scale) {
            let r = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
            if let cg = NSGraphicsContext.current?.cgContext {
                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: NSColor.black.withAlphaComponent(0.35).cgColor)
                icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                          hints: [.interpolation: NSImageInterpolation.high.rawValue])
                cg.restoreGState()
            }
            if count > 1 {
                let c = CGPoint(x: r.maxX - 3, y: r.minY + 4)
                let text = "\(count)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: roundedFont(9.5, .heavy), .foregroundColor: NSColor.white]
                let b = text.size(withAttributes: attrs)
                let w = max(14, b.width + 7)
                NSBezierPath(roundedRect: CGRect(x: c.x - w / 2, y: c.y - 7, width: w, height: 14), xRadius: 7, yRadius: 7)
                    .fill(with: NSColor(hex: "#FF4D5E"))
                text.draw(at: CGPoint(x: c.x - b.width / 2, y: c.y - b.height / 2), withAttributes: attrs)
            }
        }
    }

    // MARK: - Copying

    /// A sheet of paper with two lines on it arcs in from the top right, lands in the paws and fades.
    private static func drawCopySheet(age: TimeInterval, pose p: Pose) {
        let fly = 0.55
        let k = CGFloat(min(age / fly, 1))
        let ease = 1 - (1 - k) * (1 - k)
        // Down the right side, past the head, into the paws.
        let start = CGPoint(x: 150, y: -6), bend = CGPoint(x: 172, y: 110), end = CGPoint(x: 84, y: keyboard.minY - 4 - p.hop)
        let u = 1 - ease
        let x = u * u * start.x + 2 * u * ease * bend.x + ease * ease * end.x
        let y = u * u * start.y + 2 * u * ease * bend.y + ease * ease * end.y
        let alpha = age < fly ? 1 : max(0, 1 - CGFloat((age - fly) / 0.5))
        let size = (age < fly ? 1 : 1 - CGFloat(age - fly) * 0.4) * 22
        withTransform(at: CGPoint(x: x, y: y), rotation: (1 - k) * 0.9 - 0.08) {
            let w = size * 0.8, h = size
            let sheet = NSBezierPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: 2.5, yRadius: 2.5)
            NSColor.white.withAlphaComponent(alpha).setFill(); sheet.fill()
            sheet.lineWidth = 1.6
            NSColor(hex: "#2A1A1E").withAlphaComponent(alpha).setStroke(); sheet.stroke()
            NSColor(hex: "#5DA9FF").withAlphaComponent(alpha).setFill()
            for (i, len) in [0.62, 0.45, 0.55].enumerated() {
                CGRect(x: -w / 2 + 3.5, y: -h / 2 + 4.5 + CGFloat(i) * 4.5, width: (w - 7) * len, height: 1.8).fill()
            }
        }
    }

    // MARK: - Holidays

    /// Weather by time alone (no state): snow falling, bats circling, hearts drifting up.
    private static func drawAmbient(_ ambient: Season.Ambient, pose p: Pose) {
        let t = p.time
        switch ambient {
        case .snow:
            for i in 0..<16 {
                let seed = hash(Double(i) * 7.3)
                let speed = 14 + seed * 14
                let y = CGFloat((t * speed + seed * 400).truncatingRemainder(dividingBy: 250)) - 45
                let x = -16 + CGFloat(hash(Double(i) * 2.9)) * 192 + CGFloat(sin(t * 0.9 + Double(i))) * 6
                let r = CGFloat(1.6 + hash(Double(i) * 5.1) * 1.6)
                let flake = NSBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                NSColor.white.withAlphaComponent(0.95).setFill(); flake.fill()
                flake.lineWidth = 0.8
                NSColor(hex: "#9DB4FF").withAlphaComponent(0.8).setStroke(); flake.stroke()
            }
        case .bats:
            for i in 0..<2 {
                let k = Double(i)
                let c = CGPoint(x: 80 + CGFloat(sin(t * 0.6 + k * 3)) * 82, y: 2 + CGFloat(sin(t * 1.1 + k * 2)) * 16)
                let flap = CGFloat(sin(t * 14 + k)) * 5
                let bat = NSBezierPath()
                bat.move(to: CGPoint(x: c.x, y: c.y + 2))
                bat.curve(to: CGPoint(x: c.x - 14, y: c.y - 3 - flap), controlPoint1: CGPoint(x: c.x - 4, y: c.y - 4), controlPoint2: CGPoint(x: c.x - 10, y: c.y - 6 - flap))
                bat.curve(to: CGPoint(x: c.x, y: c.y + 2), controlPoint1: CGPoint(x: c.x - 10, y: c.y + 2), controlPoint2: CGPoint(x: c.x - 5, y: c.y + 1))
                bat.move(to: CGPoint(x: c.x, y: c.y + 2))
                bat.curve(to: CGPoint(x: c.x + 14, y: c.y - 3 - flap), controlPoint1: CGPoint(x: c.x + 4, y: c.y - 4), controlPoint2: CGPoint(x: c.x + 10, y: c.y - 6 - flap))
                bat.curve(to: CGPoint(x: c.x, y: c.y + 2), controlPoint1: CGPoint(x: c.x + 10, y: c.y + 2), controlPoint2: CGPoint(x: c.x + 5, y: c.y + 1))
                bat.fill(with: NSColor(hex: "#2A2238"))
                NSBezierPath(ovalIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 7)).fill(with: NSColor(hex: "#2A2238"))
            }
        case .hearts:
            for i in 0..<6 {
                let seed = hash(Double(i) * 4.4)
                let life = 5 + seed * 3
                let phase = CGFloat(((t + seed * 20) / life).truncatingRemainder(dividingBy: 1))
                let x = -6 + CGFloat(hash(Double(i) * 8.2)) * 172 + CGFloat(sin(t + Double(i))) * 5
                let y = 160 - phase * 200
                let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11 + CGFloat(seed) * 5, weight: .bold),
                                                             .foregroundColor: NSColor(hex: "#FF5D82").withAlphaComponent(sin(phase * .pi) * 0.85)]
                ("♥" as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
            }
        }
    }

    /// Today's gift, at the left end of the keyboard; it wiggles now and then to be noticed.
    static func giftRect(_ p: Pose) -> CGRect {
        let size: CGFloat = 32
        let base = CGRect(x: keyboard.minX - 6, y: keyboard.minY - size + 10, width: size, height: size)
        let h = PetRenderer.canvas.height, g = p.growth
        let x = 80 + (base.minX - 80) * g
        let y = h - (h - base.minY) * g - p.hop
        return CGRect(x: x, y: y, width: size * max(g, 0.85), height: size * max(g, 0.85))
    }

    private static func drawGift(_ p: Pose) {
        let r = giftRect(p)
        let cycle = p.time.truncatingRemainder(dividingBy: 4)
        let wiggle = cycle < 0.5 ? CGFloat(sin(cycle * .pi * 8)) * 0.12 : 0
        withTransform(at: CGPoint(x: r.midX, y: r.maxY), rotation: wiggle) {
            let w = r.width, h = r.height
            let box = NSBezierPath(roundedRect: CGRect(x: -w / 2, y: -h * 0.72, width: w, height: h * 0.72), xRadius: 3, yRadius: 3)
            let lid = NSBezierPath(roundedRect: CGRect(x: -w / 2 - 2, y: -h * 0.82, width: w + 4, height: h * 0.18), xRadius: 3, yRadius: 3)
            for part in [box, lid] {
                NSColor(hex: "#FF5D82").setFill(); part.fill()
                part.lineWidth = 1.8
                NSColor(hex: "#2A1A1E").setStroke(); part.stroke()
            }
            NSColor(hex: "#FFD34D").setFill()
            CGRect(x: -3, y: -h * 0.82, width: 6, height: h * 0.82).fill()
            for side in [-1.0, 1.0] as [CGFloat] {
                let bow = NSBezierPath(ovalIn: CGRect(x: side < 0 ? -12 : 1, y: -h * 0.82 - 8, width: 11, height: 8))
                NSColor(hex: "#FFD34D").setFill(); bow.fill()
                bow.lineWidth = 1.5
                NSColor(hex: "#2A1A1E").setStroke(); bow.stroke()
            }
        }
    }

    // MARK: - Meeting sign

    /// Where the sign is, in canvas coordinates: held up in front of the keyboard.
    static func signRect(_ p: Pose) -> CGRect {
        let w: CGFloat = 142, h: CGFloat = 38
        return CGRect(x: 80 - w / 2, y: keyboard.minY - 30 - p.hop, width: w, height: h)
    }

    /// A small wooden sign: "через 5 мин" (or "сейчас!") and the meeting title; a link icon when it opens a call.
    private static func drawSign(_ sign: (title: String, minutes: Int, link: Bool), pose p: Pose) {
        let rect = signRect(p)
        let appear = min(1, CGFloat(p.signAge) / 0.35)
        let pop = appear < 1 ? 0.6 + appear * 0.48 : 1
        let now = sign.minutes == 0
        let sway = CGFloat(sin(p.time * (now ? 7 : 1.6))) * (now ? 0.05 : 0.025)
        withTransform(at: CGPoint(x: rect.midX, y: rect.midY), rotation: sway, scale: pop) {
            let r = CGRect(x: -rect.width / 2, y: -rect.height / 2, width: rect.width, height: rect.height)
            // Two sticks below the board.
            for x in [r.minX + 26, r.maxX - 26] {
                NSBezierPath(roundedRect: CGRect(x: x - 2.5, y: r.maxY - 4, width: 5, height: 12), xRadius: 2, yRadius: 2)
                    .fill(with: NSColor(hex: "#8A5A34"))
            }
            let board = NSBezierPath(roundedRect: r, xRadius: 7, yRadius: 7)
            if let cg = NSGraphicsContext.current?.cgContext {
                cg.saveGState()
                cg.setShadow(offset: CGSize(width: 0, height: 2), blur: 4, color: NSColor.black.withAlphaComponent(0.3).cgColor)
                board.fill(with: NSColor(hex: now ? "#FFE7A8" : "#FFF6E3"))
                cg.restoreGState()
            }
            board.lineWidth = 2.4
            NSColor(hex: "#8A5A34").setStroke()
            board.stroke()

            let head = now ? String(localized: "сейчас!") : String(localized: "через \(sign.minutes) мин")
            let headAttrs: [NSAttributedString.Key: Any] = [.font: roundedFont(11.5, .heavy),
                                                             .foregroundColor: NSColor(hex: now ? "#E0457B" : "#7C6CF2")]
            let headSize = (head as NSString).size(withAttributes: headAttrs)
            (head as NSString).draw(at: CGPoint(x: -headSize.width / 2, y: r.minY + 3), withAttributes: headAttrs)

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: roundedFont(11, .bold),
                                                              .foregroundColor: NSColor(hex: "#3A2A1E"),
                                                              .paragraphStyle: paragraph]
            let title = sign.title.isEmpty ? String(localized: "встреча") : sign.title
            let linkRoom: CGFloat = sign.link ? 14 : 0
            (title as NSString).draw(in: CGRect(x: r.minX + 6, y: r.minY + 19, width: r.width - 12 - linkRoom, height: 16),
                                     withAttributes: titleAttrs)
            if sign.link, let icon = NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil) {
                let tinted = icon.withSymbolConfiguration(.init(paletteColors: [NSColor(hex: "#2FBF71")])) ?? icon
                tinted.draw(in: CGRect(x: r.maxX - 19, y: r.minY + 21, width: 13, height: 10), from: .zero,
                            operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
        }
    }

    // MARK: - Speech bubble

    /// A phrase above the head, up to two lines across the top of the stage.
    private static func drawSpeech(_ text: String, pose p: Pose) {
        let alpha = p.speechAlpha
        guard alpha > 0.01 else { return }
        let maxWidth: CGFloat = 180, maxHeight: CGFloat = 32
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        var attrs: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraph]
        var box = CGRect.zero
        for size: CGFloat in [13, 11.5, 10.5] {
            attrs[.font] = roundedFont(size, .bold)
            box = (text as NSString).boundingRect(with: CGSize(width: maxWidth, height: 200),
                                                  options: [.usesLineFragmentOrigin], attributes: attrs)
            if box.height <= maxHeight { break }
        }
        attrs[.foregroundColor] = NSColor(hex: "#2E2A3A").withAlphaComponent(alpha)
        let w = min(maxWidth, ceil(box.width)) + 18
        let h = min(maxHeight, ceil(box.height)) + 10
        let pop = p.speechAge < 0.2 ? 0.85 + CGFloat(p.speechAge / 0.2) * 0.15 : 1
        let bottom: CGFloat = 6
        withTransform(at: CGPoint(x: 80, y: bottom - h / 2), rotation: 0, scale: pop) {
            let r = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
            let bubble = NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10)
            let tail = NSBezierPath()
            tail.move(to: CGPoint(x: -7, y: r.maxY - 1))
            tail.line(to: CGPoint(x: 2, y: r.maxY + 9))
            tail.line(to: CGPoint(x: 7, y: r.maxY - 1))
            tail.close()
            NSColor(hex: "#4A4A58").withAlphaComponent(alpha).setStroke()
            for shape in [bubble, tail] { shape.lineWidth = 3.2; shape.lineJoinStyle = .round; shape.stroke() }
            NSColor.white.withAlphaComponent(alpha).setFill()
            bubble.fill(); tail.fill()
            let textRect = CGRect(x: -w / 2 + 9, y: -h / 2 + 5, width: w - 18, height: h - 10)
            (text as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attrs)
        }
    }

    // MARK: - Video call

    /// A small speech bubble above the left ear: "тсс" while a microphone or camera is busy.
    private static func drawHush(_ p: Pose) {
        let alpha = p.hush
        let appear = min(1, CGFloat(p.hushAge) / 0.3)
        let pop = appear < 1 ? 0.6 + appear * 0.5 : 1
        let line = NSColor(hex: "#4A4A58").withAlphaComponent(alpha)
        let fill = NSColor.white.withAlphaComponent(alpha)
        let bob = CGFloat(sin(p.time * 1.6)) * 1.2

        withTransform(at: CGPoint(x: 18, y: -14 + bob), rotation: -0.06, scale: pop) {
            let w: CGFloat = 46, h: CGFloat = 24
            let bubble = NSBezierPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), xRadius: 12, yRadius: 12)
            // Tail pointing down-right, towards the head.
            let tail = NSBezierPath()
            tail.move(to: CGPoint(x: 6, y: h / 2 - 1))
            tail.line(to: CGPoint(x: 17, y: h / 2 + 9))
            tail.line(to: CGPoint(x: 15, y: h / 2 - 3))
            tail.close()
            // Stroke both shapes at double width, then fill over them: the inner half of every line
            // disappears, the seam between bubble and tail included.
            line.setStroke()
            for shape in [bubble, tail] { shape.lineWidth = 3.2; shape.lineJoinStyle = .round; shape.stroke() }
            fill.setFill(); bubble.fill(); tail.fill()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: roundedFont(13, .heavy),
                .foregroundColor: NSColor(hex: "#7C6CF2").withAlphaComponent(alpha),
            ]
            let text = String(localized: "тсс") as NSString
            let b = text.size(withAttributes: attrs)
            text.draw(at: CGPoint(x: -b.width / 2, y: -b.height / 2), withAttributes: attrs)
        }
    }

    // MARK: - AI agent bubble

    /// A thought bubble above the right ear: "…" while the agent works, "?" when it waits for you, "✓" when done.
    private static func drawAgentBubble(_ badge: AgentBadge, time: Double) {
        let appear = min(1, CGFloat(badge.age) / 0.25)
        let pop = appear < 1 ? appear * 1.1 : 1
        let alpha = badge.alpha
        guard alpha > 0.01 else { return }
        let center = CGPoint(x: 142, y: -12)
        let pulse: CGFloat = badge.state == .waiting ? 1 + 0.05 * CGFloat(sin(time * 6)) : 1

        let line = NSColor(hex: "#4A4A58").withAlphaComponent(alpha)
        let fill = NSColor.white.withAlphaComponent(0.96 * alpha)
        // Trail of little circles towards the head.
        for (i, dot) in [(CGPoint(x: 121, y: 15), 4.0), (CGPoint(x: 113, y: 25), 2.6)].enumerated() where appear > 0.3 + CGFloat(i) * 0.2 {
            let r = CGFloat(dot.1)
            let path = NSBezierPath(ovalIn: CGRect(x: dot.0.x - r, y: dot.0.y - r, width: r * 2, height: r * 2))
            fill.setFill(); path.fill()
            path.lineWidth = 1.4; line.setStroke(); path.stroke()
        }
        withTransform(at: center, rotation: 0, scale: pop * pulse) {
            let cloud = cloudPath(width: 44, height: 28)
            fill.setFill(); cloud.fill()
            cloud.lineWidth = 1.6; line.setStroke(); cloud.stroke()

            switch badge.state {
            case .working:
                for i in 0..<3 {
                    let phase = time * 5 - Double(i) * 0.7
                    let bounce = CGFloat(max(0, sin(phase))) * 3.5
                    let r: CGFloat = 2.8
                    NSBezierPath(ovalIn: CGRect(x: CGFloat(i - 1) * 9 - r, y: -bounce - r + 1, width: r * 2, height: r * 2))
                        .fill(with: NSColor(hex: "#7C6CF2").withAlphaComponent(alpha))
                }
            case .waiting:
                let bob = CGFloat(sin(time * 5)) * 1.5
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: roundedFont(19, .black),
                    .foregroundColor: NSColor(hex: "#FF8A3D").withAlphaComponent(alpha),
                ]
                let s = "?" as NSString
                let b = s.size(withAttributes: attrs)
                s.draw(at: CGPoint(x: -b.width / 2, y: -b.height / 2 + bob), withAttributes: attrs)
            case .done:
                let draw = min(1, CGFloat(badge.age) / 0.35)
                let check = NSBezierPath()
                check.move(to: CGPoint(x: -8, y: 0))
                check.line(to: CGPoint(x: -2.5, y: 5.5))
                check.line(to: CGPoint(x: 9, y: -6))
                check.lineWidth = 3.6
                check.lineCapStyle = .round
                check.lineJoinStyle = .round
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: CGRect(x: -12, y: -12, width: 24 * draw, height: 24)).addClip()
                NSColor(hex: "#2FBF71").withAlphaComponent(alpha).setStroke()
                check.stroke()
                NSGraphicsContext.restoreGraphicsState()
            }

            if badge.count > 1 {
                let r: CGFloat = 7
                let c = CGPoint(x: 20, y: -11)
                NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                    .fill(with: NSColor(hex: "#7C6CF2").withAlphaComponent(alpha))
                let attrs: [NSAttributedString.Key: Any] = [.font: roundedFont(9.5, .heavy), .foregroundColor: NSColor.white.withAlphaComponent(alpha)]
                let s = "\(badge.count)" as NSString
                let b = s.size(withAttributes: attrs)
                s.draw(at: CGPoint(x: c.x - b.width / 2, y: c.y - b.height / 2), withAttributes: attrs)
            }
        }
    }

    // MARK: - Shapes & helpers

    /// A soft blob: an ellipse with three small bumps on top, as one outline so the stroke has no seams.
    private static func cloudPath(width w: CGFloat, height h: CGFloat) -> NSBezierPath {
        let blob = NSBezierPath()
        let rx = w / 2, ry = h / 2
        let steps = 48
        for i in 0...steps {
            let a = CGFloat(i) / CGFloat(steps) * .pi * 2
            let bump = 1 + 0.09 * max(0, -sin(a)) * abs(sin(a * 3))
            let pt = CGPoint(x: cos(a) * rx * bump, y: sin(a) * ry * bump)
            if i == 0 { blob.move(to: pt) } else { blob.line(to: pt) }
        }
        blob.close()
        blob.lineJoinStyle = .round
        return blob
    }

    private static func starPath(radius r: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        for i in 0..<8 {
            let a = CGFloat(i) / 8 * .pi * 2 - .pi / 2
            let rr = i % 2 == 0 ? r : r * 0.4
            let pt = CGPoint(x: cos(a) * rr, y: sin(a) * rr)
            if i == 0 { path.move(to: pt) } else { path.line(to: pt) }
        }
        path.close()
        return path
    }

    private static func boltPath() -> NSBezierPath {
        let pts: [CGPoint] = [(3, -16), (-9, 2), (-1, 2), (-4, 16), (9, -3), (1, -3), (5, -16)].map { CGPoint(x: $0.0, y: $0.1) }
        let path = NSBezierPath()
        path.move(to: pts[0])
        pts.dropFirst().forEach { path.line(to: $0) }
        path.close()
        return path
    }

    /// Teardrop with the point up.
    private static func drop(center c: CGPoint, size s: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: CGPoint(x: c.x, y: c.y - s * 0.75))
        path.curve(to: CGPoint(x: c.x, y: c.y + s * 0.5),
                   controlPoint1: CGPoint(x: c.x - s * 0.15, y: c.y - s * 0.3),
                   controlPoint2: CGPoint(x: c.x - s * 0.55, y: c.y + s * 0.5))
        path.curve(to: CGPoint(x: c.x, y: c.y - s * 0.75),
                   controlPoint1: CGPoint(x: c.x + s * 0.55, y: c.y + s * 0.5),
                   controlPoint2: CGPoint(x: c.x + s * 0.15, y: c.y - s * 0.3))
        path.close()
        return path
    }

    static func roundedFont(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    private static func withTransform(at point: CGPoint, rotation: CGFloat, scale: CGFloat = 1, _ body: () -> Void) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        cg.translateBy(x: point.x, y: point.y)
        cg.rotate(by: rotation)
        cg.scaleBy(x: scale, y: scale)
        body()
        cg.restoreGState()
    }
}

private extension NSBezierPath {
    func fill(with color: NSColor) { color.setFill(); fill() }
}
