import AppKit

/// Everything that changes from frame to frame. Produced by `PetBrain`, drawn by `PetRenderer`.
struct Pose {
    var leftPaw: CGFloat = 0      // 0 resting, 1 hitting the keyboard
    var rightPaw: CGFloat = 0
    var cover: CGFloat = 0        // 0 paws on keyboard, 1 paws over the eyes
    var blink: CGFloat = 0        // 0 open, 1 closed
    var sleep: CGFloat = 0        // 0 awake, 1 asleep
    var happy: CGFloat = 0        // 0 neutral, 1 being petted
    var look = CGPoint.zero       // where the pupils point, -1...1 on each axis
    var breath: CGFloat = 0       // -1...1
    var tail: CGFloat = 0         // -1...1
    var time: Double = 0
    var hearts: [(x: CGFloat, age: CGFloat)] = []   // age 0...1
    var earTwitch: CGFloat = 0    // -1 left ear flicks … 1 right ear flicks
    var earPerk: CGFloat = 0      // -1 flattened … 1 pricked up
    var blep: CGFloat = 0         // 0…1 tongue tip out while concentrating
    var surprise: CGFloat = 0     // 0…1 wide eyes and an "o" mouth
    var squeeze: CGFloat = 0      // 0…1 eyes squeezed shut "> <" after a boop
    var tilt: CGFloat = 0         // -1…1 head tilted to the left or right (curious)
    var slowBlink: CGFloat = 0    // 0…1 lids slowly lowered: a cat's "kiss" at a resting cursor
    var dilate: CGFloat = 0       // 0…1 pupils widened (cursor close, petting)
    var purr: CGFloat = 0         // 0…1 purring: a fine tremble
    var offer: CGFloat = 0        // 0…1 the paw holding a file reaches out to the cursor

    // Whole-body motion (applied to any kind of pet)
    var hop: CGFloat = 0          // points above the ground
    var stretch: CGFloat = 0      // -1 squashed ... 1 stretched up

    // Effects around the pet
    var heat: CGFloat = 0         // 0...1, typing speed: sparks and fire
    var combo = 0
    var comboAlpha: CGFloat = 0
    var comboPop: CGFloat = 0     // 1 right after a milestone
    var particles: [Particle] = []
    var labels: [FloatLabel] = []
    var sweat: CGFloat = 0        // "phew" after a long fast run
    var lowBattery: CGFloat?      // battery level when it is low and not charging
    var agent: AgentBadge?
    var hush: CGFloat = 0         // 0…1 on a video call: a "shh" bubble
    var hushAge: Double = 10      // seconds since the call started
    var drowsy: CGFloat = 0       // 0…1 tired: heavy upper lids
    var growth: CGFloat = 1       // whole-pet size by growth stage
    var stage: PetLife.Stage = .adult
    var youth: CGFloat = 0        // 1 baby, 0.5 teen, 0 adult: child proportions

    init() {}

    /// The same pose at another stage (a stage's own frames pick their frame as if grown up).
    init(stage: PetLife.Stage, base: Pose) {
        self = base
        self.stage = stage
    }
    var form: PetLife.Form?       // rare look of a grown-up pet
    var shelfIcon: NSImage?       // the newest file the pet holds
    var shelfCount = 0
    var shelfPop: CGFloat = 0     // 1 right after a file was caught
    var shelfHover: CGFloat = 0   // 0…1 a file is being dragged over the pet
    var flow: CGFloat = 0         // 0…1 in flow: a calm aura
    var sway: CGFloat = 0         // -1…1 leaning left or right (dancing to music)
    var hat: Season.Hat?          // holiday hat on the head
    var ambient: Season.Ambient?  // holiday weather around the pet
    var gift = false              // today's surprise waits to be opened
    var glow = false              // a surprise made the pet shine for the day
    var copyAge: TimeInterval?    // seconds since something was copied (a sheet flies in)
    var speech: String?           // a phrase in a speech bubble (petdesk://say)
    var speechAge: Double = 0
    var speechAlpha: CGFloat = 0
    var sign: (title: String, minutes: Int, link: Bool)?   // a meeting soon: minutes left, 0 = now
    var signAge: Double = 0
}

/// Draws a pet into a 160×160 point canvas with a flipped (top-left origin) coordinate system.
/// The art itself is laid out in 160×140 and shifted down by `headroom` so long ears and hearts fit.
enum PetRenderer {
    static let headroom: CGFloat = 32
    static let canvas = CGSize(width: 160, height: 140 + headroom)
    /// Room around the canvas for effects: the combo counter, the agent bubble, confetti.
    static let margin = (top: CGFloat(40), side: CGFloat(24))
    /// The window content: the canvas plus margins on the top and the sides.
    static let stage = CGSize(width: canvas.width + margin.side * 2, height: canvas.height + margin.top)

    /// The pet with its effects, in canvas coordinates (the caller places the canvas inside the stage).
    static func drawScene(_ pet: Pet, pose p: Pose) {
        EffectsRenderer.keyboard = keyboardRect(for: pet)
        if case .vector = pet.art { EffectsRenderer.handHoldsShelf = true } else { EffectsRenderer.handHoldsShelf = false }
        EffectsRenderer.drawBehind(p)
        if let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            // Squash and stretch around the bottom center, lifted by the hop.
            cg.translateBy(x: canvas.width / 2, y: canvas.height - p.hop)
            cg.rotate(by: p.sway * 0.07)
            cg.scaleBy(x: (1 - p.stretch * 0.1) * p.growth, y: (1 + p.stretch * 0.14) * p.growth)
            cg.translateBy(x: -canvas.width / 2, y: -canvas.height)
            draw(pet, pose: p)
            if let hat = p.hat { HatRenderer.draw(hat, top: headTop(pet, pose: p), time: p.time) }
            cg.restoreGState()
        }
        EffectsRenderer.drawFront(p)
    }

    static func draw(_ pet: Pet, pose p: Pose) {
        switch pet.art {
        case .vector(let spec): draw(spec, pose: p)
        case .pixel(let spec): PixelRenderer.draw(spec, pose: p)
        case .sprite(let sprites): drawSprite(sprites.frame(for: p), pose: p)
        }
    }

    /// Image frames fill the canvas; a slight squash from the bottom keeps them breathing.
    private static func drawSprite(_ image: NSImage, pose p: Pose) {
        let squash = 1 + p.breath * 0.006
        let h = canvas.height * squash
        image.draw(in: CGRect(x: 0, y: canvas.height - h, width: canvas.width, height: h),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
    }

    /// The top of the pet's head, in canvas coordinates (hats sit here).
    static func headTop(_ pet: Pet, pose p: Pose) -> CGFloat {
        switch pet.art {
        case .vector(let spec):
            let neck = spec.neck == true
            // Eyes on top of the head (frog): the hat rests on them instead of covering them.
            let look = spec.look(for: p.stage)
            let above: CGFloat = look.eyeBumps == true ? 56 : neck ? 34 : 40
            // A baby's head is bigger, grown up from the chin (38 below the head center).
            let grow = look.childLook == false ? 0 : VectorPet.babyHead * p.youth
            return headroom + (neck ? 40 : 58) + p.sleep * 9 + p.breath * 0.8 - above - (above + 38) * grow
        case .pixel:
            return 48 + (p.sleep > 0.5 ? 6 : 0)
        case .sprite:
            return 50
        }
    }

    /// Where a pet's keyboard sits in canvas coordinates (effects follow it).
    static func keyboardRect(for pet: Pet) -> CGRect {
        if case .vector = pet.art { return VectorPet.keyboard.offsetBy(dx: 0, dy: headroom) }
        return CGRect(x: 14, y: 146, width: 132, height: 22)
    }

    static func draw(_ spec: PetSpec, pose p: Pose) {
        let shift = NSAffineTransform()
        shift.translateX(by: 0, yBy: headroom)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        shift.concat()
        VectorPet(spec: spec.look(for: p.stage), pose: p).draw()
        drawZzz(pose: p, hx: 80, hy: 58 + p.sleep * 9)
        drawHearts(pose: p)
    }

    static func drawZzz(pose p: Pose, hx: CGFloat, hy: CGFloat) {
        guard p.sleep > 0.5 else { return }
        let alpha = (p.sleep - 0.5) * 2
        for i in 0..<3 {
            let phase = CGFloat((p.time * 0.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1))
            let size = 9 + CGFloat(i) * 3
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size, weight: .heavy),
                .foregroundColor: NSColor(hex: "#9DB4FF").withAlphaComponent(alpha * (1 - phase)),
            ]
            ("z" as NSString).draw(at: CGPoint(x: hx + 38 + phase * 14, y: hy - 30 - phase * 26), withAttributes: attrs)
        }
    }

    static func drawHearts(pose p: Pose) {
        for heart in p.hearts {
            let y = 34 - heart.age * 34
            let s = 10 + heart.age * 4
            let path = heartPath(center: CGPoint(x: heart.x, y: y), size: s)
            path.fill(with: NSColor(hex: "#FF5D82").withAlphaComponent(1 - heart.age))
        }
    }

    // MARK: - Helpers

    private static func heartPath(center c: CGPoint, size s: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: CGPoint(x: c.x, y: c.y + s * 0.45))
        path.curve(to: CGPoint(x: c.x - s * 0.5, y: c.y - s * 0.1), controlPoint1: CGPoint(x: c.x - s * 0.2, y: c.y + s * 0.25), controlPoint2: CGPoint(x: c.x - s * 0.5, y: c.y + s * 0.15))
        path.curve(to: CGPoint(x: c.x, y: c.y - s * 0.25), controlPoint1: CGPoint(x: c.x - s * 0.5, y: c.y - s * 0.45), controlPoint2: CGPoint(x: c.x - s * 0.1, y: c.y - s * 0.45))
        path.curve(to: CGPoint(x: c.x + s * 0.5, y: c.y - s * 0.1), controlPoint1: CGPoint(x: c.x + s * 0.1, y: c.y - s * 0.45), controlPoint2: CGPoint(x: c.x + s * 0.5, y: c.y - s * 0.45))
        path.curve(to: CGPoint(x: c.x, y: c.y + s * 0.45), controlPoint1: CGPoint(x: c.x + s * 0.5, y: c.y + s * 0.15), controlPoint2: CGPoint(x: c.x + s * 0.2, y: c.y + s * 0.25))
        return path
    }

    private static func fillStroke(_ path: NSBezierPath, _ fill: NSColor, _ stroke: NSColor, width: CGFloat = 2) {
        fill.setFill(); path.fill()
        path.lineWidth = width
        stroke.setStroke(); path.stroke()
    }

    private static func strokeLine(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
        path.lineWidth = width
        path.lineCapStyle = .round
        color.setStroke(); path.stroke()
    }

    static func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    static func ease(_ t: CGFloat) -> CGFloat { let x = min(max(t, 0), 1); return x * x * (3 - 2 * x) }
}

private extension NSBezierPath {
    func fill(with color: NSColor) { color.setFill(); fill() }
}
