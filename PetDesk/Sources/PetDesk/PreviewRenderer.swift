import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Offline rendering of the pets:
/// - `PetDesk --preview out.png` — every pet in every state in one image (for checking the art).
/// - `PetDesk --export-sprites dir` — transparent PNG per pet and state, plus one sheet per pet.
/// - `PetDesk --export-icon AppIcon.iconset` — the app icon in every size `iconutil` expects.
/// - `PetDesk --export-dmg-background dir` — the DMG window background, at 1x and 2x.
/// - `PetDesk --demo-gif out.gif [pet-id]` — the animation at the top of the README.
/// - `PetDesk --social-preview out.png` — the 1280×640 card GitHub shows for a link to the repository.
enum PreviewRenderer {
    static var states: [(name: String, pose: Pose)] {
        var list: [(String, Pose)] = [("idle", Pose())]
        var p = Pose(); p.look = CGPoint(x: -1, y: 0.3); list.append(("look_left", p))
        p = Pose(); p.look = CGPoint(x: 1, y: 0.3); list.append(("look_right", p))
        p = Pose(); p.blink = 0.85; list.append(("blink", p))
        p = Pose(); p.leftPaw = 1; p.look = CGPoint(x: -0.3, y: 0.9); list.append(("typing_left", p))
        p = Pose(); p.rightPaw = 1; p.look = CGPoint(x: 0.3, y: 0.9); list.append(("typing_right", p))
        p = Pose(); p.cover = 1; list.append(("password", p))
        p = Pose(); p.sleep = 1; p.time = 0.4; list.append(("sleep", p))
        p = Pose(); p.happy = 1; p.hearts = [(64, 0.2), (98, 0.55)]; list.append(("petted", p))
        p = Pose(); p.tilt = 1; p.look = CGPoint(x: 0.4, y: -0.3); list.append(("curious", p))
        p = Pose(); p.slowBlink = 0.6; list.append(("slow_blink", p))
        p = Pose(); p.dilate = 1; p.look = CGPoint(x: 0.5, y: -0.2); list.append(("cursor_near", p))
        let file = NSWorkspace.shared.icon(for: .pdf)
        p = Pose(); p.shelfIcon = file; p.shelfCount = 3; list.append(("holds_file", p))
        p = Pose(); p.shelfIcon = file; p.shelfCount = 3; p.offer = 1; p.dilate = 1; p.look = CGPoint(x: 0.8, y: -0.3)
        list.append(("offers_file", p))
        return list
    }

    static func render(to path: String) {
        let pets = PetLibrary.loadAll()
        let list = states
        let scale: CGFloat = 2
        let cell = CGSize(width: PetRenderer.canvas.width * scale, height: PetRenderer.canvas.height * scale)
        let size = CGSize(width: cell.width * CGFloat(list.count), height: cell.height * CGFloat(pets.count))
        let png = image(size: size) { cg in
            for (row, pet) in pets.enumerated() {
                for (col, state) in list.enumerated() {
                    let origin = CGPoint(x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height)
                    // alternating background so both dark and light pets are visible
                    ((row + col) % 2 == 0 ? NSColor(white: 0.86, alpha: 1) : NSColor(white: 0.55, alpha: 1)).setFill()
                    CGRect(origin: origin, size: cell).fill()
                    cg.saveGState()
                    cg.translateBy(x: origin.x, y: origin.y)
                    cg.scaleBy(x: scale, y: scale)
                    PetRenderer.draw(pet, pose: state.pose)
                    cg.restoreGState()
                    (state.name as NSString).draw(at: CGPoint(x: origin.x + 6, y: origin.y + 4),
                                                  withAttributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.black])
                }
            }
        }
        try? png?.write(to: URL(fileURLWithPath: path))
    }

    /// `PetDesk --preview-stages out.png` — every pet as a baby, a teen and a grown-up, side by side.
    static func renderStages(to path: String) {
        let pets = PetLibrary.loadAll()
        let stages: [PetLife.Stage] = [.baby, .teen, .adult]
        let scale: CGFloat = 2
        let cell = CGSize(width: PetRenderer.stage.width * scale, height: PetRenderer.stage.height * scale)
        let png = image(size: CGSize(width: cell.width * CGFloat(stages.count), height: cell.height * CGFloat(pets.count))) { cg in
            for (row, pet) in pets.enumerated() {
                for (col, stage) in stages.enumerated() {
                    let origin = CGPoint(x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height)
                    ((row + col) % 2 == 0 ? NSColor(white: 0.86, alpha: 1) : NSColor(hex: "#3A4A63")).setFill()
                    CGRect(origin: origin, size: cell).fill()
                    let brain = PetBrain()
                    brain.vitals = Vitals(stage: stage)
                    let pose = brain.pose(pointer: CGPoint(x: 0, y: -40), systemIdle: 0)
                    cg.saveGState()
                    cg.translateBy(x: origin.x, y: origin.y)
                    cg.scaleBy(x: scale, y: scale)
                    cg.translateBy(x: PetRenderer.margin.side, y: PetRenderer.margin.top)
                    PetRenderer.drawScene(pet, pose: pose)
                    if let hat = Optional(Season.Hat.santa), row == 0 {
                        // The first row also checks that a hat still sits on a bigger baby head.
                        cg.saveGState()
                        cg.translateBy(x: PetRenderer.canvas.width / 2, y: PetRenderer.canvas.height)
                        cg.scaleBy(x: pose.growth, y: pose.growth)
                        cg.translateBy(x: -PetRenderer.canvas.width / 2, y: -PetRenderer.canvas.height)
                        HatRenderer.draw(hat, top: PetRenderer.headTop(pet, pose: pose), time: 0)
                        cg.restoreGState()
                    }
                    cg.restoreGState()
                    (stage.title as NSString).draw(at: CGPoint(x: origin.x + 6, y: origin.y + cell.height - 20),
                                                   withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                                                    .foregroundColor: NSColor(hex: "#E0457B")])
                }
            }
        }
        try? png?.write(to: URL(fileURLWithPath: path))
    }

    /// `PetDesk --preview-effects out.png [pet-id]` — the reactions, played on a simulated clock.
    static func renderEffects(to path: String, petId: String? = nil) {
        let pets = PetLibrary.loadAll()
        let pet = pets.first { $0.id == petId } ?? pets[0]
        let scenes = effectScenes()
        let scale: CGFloat = 2, cols = 4
        let cell = CGSize(width: PetRenderer.stage.width * scale, height: PetRenderer.stage.height * scale)
        let rows = (scenes.count + cols - 1) / cols
        let png = image(size: CGSize(width: cell.width * CGFloat(cols), height: cell.height * CGFloat(rows))) { cg in
            for (i, scene) in scenes.enumerated() {
                let origin = CGPoint(x: CGFloat(i % cols) * cell.width, y: CGFloat(i / cols) * cell.height)
                ((i / cols + i % cols) % 2 == 0 ? NSColor(white: 0.86, alpha: 1) : NSColor(hex: "#3A4A63")).setFill()
                CGRect(origin: origin, size: cell).fill()
                cg.saveGState()
                cg.translateBy(x: origin.x, y: origin.y)
                cg.scaleBy(x: scale, y: scale)
                cg.translateBy(x: PetRenderer.margin.side, y: PetRenderer.margin.top)
                PetRenderer.drawScene(pet, pose: scene.pose)
                cg.restoreGState()
                (scene.name as NSString).draw(at: CGPoint(x: origin.x + 6, y: origin.y + cell.height - 20),
                                              withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                                                               .foregroundColor: NSColor(hex: "#E0457B")])
            }
        }
        try? png?.write(to: URL(fileURLWithPath: path))
    }

    /// A looping GIF on a simulated clock: typing that builds a combo, a password (paws over the eyes),
    /// then petting with the cursor.
    static func renderDemo(to path: String, petId: String? = nil) {
        let pets = PetLibrary.loadAll()
        let pet = pets.first { $0.id == petId } ?? pets[0]
        let fps = 15.0, scale: CGFloat = 1.5
        let size = CGSize(width: (PetRenderer.stage.width * scale).rounded(), height: (PetRenderer.stage.height * scale).rounded())
        let clock = FakeClock()
        let brain = PetBrain()
        brain.clock = { clock.t }
        brain.resetClock()
        brain.bestCombo = 0
        let start = clock.t
        var nextKey = 0.0, left = false
        var frames: [CGImage] = []
        let length = 11.5
        for i in 0..<Int(length * fps) {
            let time = Double(i) / fps
            let keyEvery: Double? = (1.2..<6.0).contains(time) ? 0.11 : (7.4..<8.8).contains(time) ? 0.16 : nil
            brain.passwordGuard = (7.2..<9.2).contains(time)
            if (9.8..<11.0).contains(time) { brain.stroked(by: 14) }
            // Sub-steps at 60 Hz, so key presses and particles run as in the app.
            for _ in 0..<4 {
                let t = clock.t - start
                if let keyEvery, t >= nextKey {
                    left.toggle()
                    brain.keyPressed(leftHand: left)
                    nextKey = t + keyEvery
                } else if keyEvery == nil {
                    nextKey = t
                }
                clock.t += 1 / (fps * 4)
            }
            let pose = brain.pose(pointer: .zero, systemIdle: 0)
            if let frame = bitmap(size: size, { cg in
                NSColor(srgbRed: 1.00, green: 0.95, blue: 0.89, alpha: 1).setFill()
                CGRect(origin: .zero, size: size).fill()
                cg.scaleBy(x: scale, y: scale)
                cg.translateBy(x: PetRenderer.margin.side, y: PetRenderer.margin.top)
                PetRenderer.drawScene(pet, pose: pose)
            }) { frames.append(frame) }
        }
        let url = URL(fileURLWithPath: path) as CFURL
        guard let gif = CGImageDestinationCreateWithURL(url, UTType.gif.identifier as CFString, frames.count, nil) else { return }
        CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frameProperties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary
        for frame in frames { CGImageDestinationAddImage(gif, frame, frameProperties) }
        CGImageDestinationFinalize(gif)
    }

    private final class FakeClock { var t = ProcessInfo.processInfo.systemUptime }

    private static func effectScenes() -> [(name: String, pose: Pose)] {
        var out: [(String, Pose)] = []
        func scene(_ name: String, _ play: (PetBrain, (Double, Double?) -> Pose) -> Pose) {
            let clock = FakeClock()
            let brain = PetBrain()
            brain.clock = { clock.t }
            brain.resetClock()
            brain.bestCombo = 0
            // Runs frames at 30 fps for `seconds`, pressing a key every `keyEvery` seconds.
            var left = false
            let advance: (Double, Double?) -> Pose = { seconds, keyEvery in
                var pose = Pose()
                var nextKey = clock.t
                let end = clock.t + seconds
                while clock.t < end {
                    if let keyEvery, clock.t >= nextKey { left.toggle(); brain.keyPressed(leftHand: left); nextKey += keyEvery }
                    pose = brain.pose(pointer: .zero, systemIdle: 0)
                    clock.t += 1.0 / 30
                }
                return pose
            }
            out.append((name, play(brain, advance)))
        }
        scene("в ударе ×120") { _, run in run(11, 0.09) }
        scene("×100!") { _, run in run(9.05, 0.09) }
        scene("фух + рекорд") { _, run in _ = run(14, 0.09); return run(2.6, nil) }
        scene("частые клики") { b, run in
            for _ in 0..<5 { b.mouseClicked(); _ = run(0.14, nil) }
            return run(0.05, nil)
        }
        scene("бип по питомцу") { b, run in b.booped(); return run(0.12, nil) }
        scene("проснулся") { b, run in b.dozeOff(); _ = run(2, nil); b.wakeUp(); return run(1.7, nil) }
        scene("зарядка") { b, run in
            b.powerChanged(.init(level: 0.4, onAC: false)); _ = run(0.5, nil)
            b.powerChanged(.init(level: 0.4, onAC: true)); return run(0.22, nil)
        }
        scene("батарея 8% + жарко") { b, run in
            b.powerChanged(.init(level: 0.08, onAC: false)); b.hot = true
            _ = run(2.0, nil); return run(0.35, nil)
        }
        scene("агент работает") { b, run in
            b.agentUpdate(.init(id: "a", source: "claude", state: .working)); return run(1.3, nil)
        }
        scene("агент ждёт") { b, run in
            b.agentUpdate(.init(id: "a", source: "claude", state: .waiting)); return run(0.55, nil)
        }
        scene("агент готов") { b, run in
            b.agentUpdate(.init(id: "a", source: "claude", state: .working)); _ = run(0.5, nil)
            b.agentUpdate(.init(id: "a", source: "claude", state: .done)); return run(0.35, nil)
        }
        scene("2 агента работают") { b, run in
            b.agentUpdate(.init(id: "a", source: "claude", state: .working))
            b.agentUpdate(.init(id: "b", source: "codex", state: .working)); return run(1.0, nil)
        }
        scene("команда ok") { b, run in
            b.taskFinished(.init(ok: true, name: "npm", seconds: 42)); return run(0.3, nil)
        }
        scene("команда упала") { b, run in
            b.taskFinished(.init(ok: false, name: "cargo", seconds: 95)); return run(0.6, nil)
        }
        scene("малыш, устал") { b, run in
            b.vitals = Vitals(stage: .baby, mood: 0.5, energy: 0.05); return run(4, nil)
        }
        scene("подросток, грустит") { b, run in
            b.vitals = Vitals(stage: .teen, mood: 0.2, energy: 0.8); return run(1, nil)
        }
        scene("вырос: сияющий") { b, run in
            b.vitals = Vitals(stage: .adult, form: .shining, mood: 0.9); b.grewUp(to: .adult); return run(0.5, nil)
        }
        scene("взрослый: ночной") { b, run in
            b.vitals = Vitals(stage: .adult, form: .night); return run(1.3, nil)
        }
        scene("злые клики") { b, run in
            for _ in 0..<15 { b.mouseClicked(); _ = run(0.1, nil) }
            return run(0.1, nil)
        }
        scene("перерыв?") { b, run in
            b.vitals = Vitals(stage: .adult, energy: 0.3, workStreak: 80 * 60)
            _ = run(0.2, nil); return run(0.8, nil)
        }
        scene("тащат файл") { b, run in b.shelfHover = true; return run(0.5, nil) }
        scene("поймал файл") { b, run in
            b.shelf = (icon: NSWorkspace.shared.icon(for: .pdf), count: 3); b.shelfReceived(3); return run(0.15, nil)
        }
        scene("держит файл, малыш") { b, run in
            b.vitals = Vitals(stage: .baby); b.shelf = (icon: NSWorkspace.shared.icon(for: .zip), count: 1); return run(1, nil)
        }
        scene("скажи: короткое") { b, run in b.say("Привет! 👋"); return run(0.6, nil) }
        scene("скажи: длинное") { b, run in
            b.say("Через 5 минут созвон с командой, не забудь налить чай"); return run(0.6, nil)
        }
        scene("танец") { b, run in b.react(.dance); return run(1.1, nil) }
        scene("любовь") { b, run in b.react(.love); return run(0.9, nil) }
        scene("встреча через 5 мин") { b, run in
            b.meeting = ("Дейли команды PetDesk", Date().addingTimeInterval(4 * 60 + 30), true); return run(0.6, nil)
        }
        scene("встреча сейчас") { b, run in
            b.meeting = ("Созвон с дизайнером по иконкам", Date().addingTimeInterval(-20), false); return run(1, nil)
        }
        scene("музыка: влево") { b, run in b.musicPlaying = true; return run(4.25, nil) }
        scene("музыка: вправо") { b, run in b.musicPlaying = true; return run(4.75, nil) }
        scene("поток") { b, run in b.inFlow = true; return run(6, 0.6) }
        scene("конец потока") { b, run in b.flowEnded(after: 42 * 60); return run(0.4, nil) }
        scene("взрослый: агент думает") { b, run in
            b.agentUpdate(.init(id: "a", source: "claude", state: .working)); return run(1.0, nil) }
        scene("малыш: агент думает") { b, run in
            b.vitals = Vitals(stage: .baby); b.agentUpdate(.init(id: "a", source: "claude", state: .working)); return run(1.0, nil) }
        scene("подросток: говорит") { b, run in b.vitals = Vitals(stage: .teen); b.say("Привет!"); return run(0.5, nil) }
        scene("малыш: тсс, ×4") { b, run in
            b.vitals = Vitals(stage: .baby); b.onCall = true; _ = run(1.2, nil); b.onCall = false
            for _ in 0..<3 { b.copied(); _ = run(0.8, nil) }; b.copied(); return run(0.3, nil) }
        scene("копирование: летит") { b, run in b.copied(); return run(0.25, nil) }
        scene("копирование: поймал") { b, run in b.copied(); return run(0.62, nil) }
        scene("копирование ×4") { b, run in for _ in 0..<3 { b.copied(); _ = run(0.8, nil) }; b.copied(); return run(0.3, nil) }
        scene("зима") { b, run in b.season = .winter; return run(2, nil) }
        scene("новогодняя ночь") { b, run in b.season = .newYearNight; return run(2.5, nil) }
        scene("хэллоуин") { b, run in b.season = .halloween; return run(1.3, nil) }
        scene("валентин") { b, run in b.season = .valentine; return run(3, nil) }
        scene("день рождения") { b, run in b.season = .birthday(years: 1); b.say("Мне сегодня год!"); return run(0.5, nil) }
        scene("зима, малыш спит") { b, run in b.season = .winter; b.vitals = Vitals(stage: .baby); b.react(.sleep); return run(3, nil) }
        scene("подарок") { b, run in b.gift = true; return run(0.2, nil) }
        scene("подарок открыт") { b, run in b.gift = true; b.openGift(.glow); return run(0.4, nil) }
        scene("созвон") { b, run in b.onCall = true; return run(1.0, nil) }
        scene("созвон + печать") { b, run in b.onCall = true; b.mouseClicked(); return run(3, 0.09) }
        return out
    }

    static func exportSprites(to dir: String, scale: CGFloat = 4) {
        let root = URL(fileURLWithPath: dir, isDirectory: true)
        let cell = CGSize(width: PetRenderer.canvas.width * scale, height: PetRenderer.canvas.height * scale)
        let list = states
        for pet in PetLibrary.builtIn {
            let folder = root.appendingPathComponent(pet.id, isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for state in list {
                let png = image(size: cell) { cg in drawPet(pet, state.pose, cg: cg, at: .zero, scale: scale) }
                try? png?.write(to: folder.appendingPathComponent("\(state.name).png"))
            }
            // One horizontal sheet, states in the order above.
            let sheet = image(size: CGSize(width: cell.width * CGFloat(list.count), height: cell.height)) { cg in
                for (i, state) in list.enumerated() {
                    drawPet(pet, state.pose, cg: cg, at: CGPoint(x: CGFloat(i) * cell.width, y: 0), scale: scale)
                }
            }
            try? sheet?.write(to: root.appendingPathComponent("\(pet.id)_sheet.png"))
        }
    }

    // MARK: - Helpers

    private static func drawPet(_ pet: PetSpec, _ pose: Pose, cg: CGContext, at origin: CGPoint, scale: CGFloat) {
        cg.saveGState()
        cg.translateBy(x: origin.x, y: origin.y)
        cg.scaleBy(x: scale, y: scale)
        PetRenderer.draw(pet, pose: pose)
        cg.restoreGState()
    }

    /// The app icon: the first built-in pet on a rounded tile, laid out on the macOS icon grid
    /// (an 824 pt tile with a 185 pt corner radius inside a 1024 pt canvas, the rest left for the shadow).
    static func renderIcon(to dir: String) {
        let pet = PetLibrary.loadAll()[0]
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let side = CGFloat(points * scale)
                let suffix = scale == 2 ? "@2x" : ""
                let png = image(size: CGSize(width: side, height: side)) { cg in
                    cg.scaleBy(x: side / 1024, y: side / 1024)
                    drawIcon(pet, cg: cg)
                }
                try? png?.write(to: url.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
            }
        }
    }

    /// The DMG window: 640×520 pt. The app icon and the Applications link sit on the top row
    /// (centers at x 160 and 480, y 165, see tools/dmg-settings.py); below them, how to get past Gatekeeper.
    static let dmgWindow = CGSize(width: 640, height: 520)

    static func renderDMGBackground(to dir: String) {
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for scale in [1, 2] {
            let size = CGSize(width: dmgWindow.width * CGFloat(scale), height: dmgWindow.height * CGFloat(scale))
            let png = image(size: size) { cg in
                cg.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                drawDMGBackground(cg)
            }
            try? png?.write(to: url.appendingPathComponent(scale == 2 ? "background@2x.png" : "background.png"))
        }
    }

    private static func drawDMGBackground(_ cg: CGContext) {
        let colors = [NSColor(srgbRed: 1.00, green: 0.97, blue: 0.92, alpha: 1).cgColor,
                      NSColor(srgbRed: 1.00, green: 0.90, blue: 0.82, alpha: 1).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
            cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: dmgWindow.height), options: [])
        }
        let accent = NSColor(srgbRed: 0.93, green: 0.48, blue: 0.30, alpha: 1)

        // Arrow from the app to Applications.
        let arrow = NSBezierPath()
        arrow.move(to: CGPoint(x: 250, y: 165))
        arrow.line(to: CGPoint(x: 382, y: 165))
        arrow.lineWidth = 6
        arrow.lineCapStyle = .round
        arrow.setLineDash([2, 12], count: 2, phase: 0)
        accent.setStroke()
        arrow.stroke()
        let head = NSBezierPath()
        head.move(to: CGPoint(x: 376, y: 151))
        head.line(to: CGPoint(x: 392, y: 165))
        head.line(to: CGPoint(x: 376, y: 179))
        head.lineWidth = 6
        head.lineCapStyle = .round
        head.lineJoinStyle = .round
        head.stroke()

        // How to open an app macOS cannot verify (macOS 15 dropped Control-click → Open).
        let card = CGRect(x: 32, y: 304, width: 576, height: 170)
        NSColor(white: 1, alpha: 0.72).setFill()
        NSBezierPath(roundedRect: card, xRadius: 16, yRadius: 16).fill()
        let steps: [(String, String)] = [
            ("Перетащите PetDesk в «Программы»", "Drag PetDesk to Applications"),
            ("Откройте PetDesk и нажмите «Готово» в предупреждении", "Open PetDesk and click Done in the warning"),
            ("Конфиденциальность и безопасность → «Всё равно открыть»",
             "System Settings → Privacy & Security → Open Anyway"),
        ]
        let main: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 14, weight: .semibold),
                                                   .foregroundColor: NSColor(white: 0.15, alpha: 1)]
        let sub: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12),
                                                  .foregroundColor: NSColor(white: 0.42, alpha: 1)]
        let number: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 14, weight: .bold),
                                                     .foregroundColor: NSColor.white]
        for (i, step) in steps.enumerated() {
            let top = card.minY + 20 + CGFloat(i) * 50
            let badge = CGRect(x: card.minX + 20, y: top + 2, width: 28, height: 28)
            accent.setFill()
            NSBezierPath(ovalIn: badge).fill()
            let digit = NSAttributedString(string: "\(i + 1)", attributes: number)
            let size = digit.size()
            digit.draw(at: CGPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2))
            (step.0 as NSString).draw(at: CGPoint(x: badge.maxX + 14, y: top - 1), withAttributes: main)
            (step.1 as NSString).draw(at: CGPoint(x: badge.maxX + 14, y: top + 18), withAttributes: sub)
        }
    }

    static func renderSocialPreview(to path: String) {
        let size = CGSize(width: 1280, height: 640)
        let png = image(size: size) { cg in
            let colors = [NSColor(srgbRed: 1.00, green: 0.93, blue: 0.82, alpha: 1).cgColor,
                          NSColor(srgbRed: 0.99, green: 0.75, blue: 0.58, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            }
            let title = NSAttributedString(string: "PetDesk", attributes: [
                .font: NSFont.systemFont(ofSize: 104, weight: .heavy), .foregroundColor: NSColor(white: 0.12, alpha: 1)])
            let tagline = NSAttributedString(string: "A tiny desktop pet for macOS that types along with you", attributes: [
                .font: NSFont.systemFont(ofSize: 36, weight: .medium), .foregroundColor: NSColor(white: 0.25, alpha: 1)])
            title.draw(at: CGPoint(x: (size.width - title.size().width) / 2, y: 70))
            tagline.draw(at: CGPoint(x: (size.width - tagline.size().width) / 2, y: 200))

            // Every built-in pet at its keyboard, paws taking turns.
            let pets = PetLibrary.loadAll().filter { pet in PetLibrary.builtIn.contains { $0.id == pet.id } }
            let canvas = PetRenderer.canvas
            let source = CGRect(x: 0, y: PetRenderer.headroom, width: canvas.width, height: canvas.height - PetRenderer.headroom)
            let slot = (size.width - 80) / CGFloat(max(pets.count, 1))
            let scale = slot / source.width
            for (i, pet) in pets.enumerated() {
                var pose = Pose()
                if i % 2 == 0 { pose.leftPaw = 1 } else { pose.rightPaw = 1 }
                pose.look = CGPoint(x: 0, y: 0.6)
                cg.saveGState()
                cg.translateBy(x: 40 + CGFloat(i) * slot, y: size.height - 40 - source.height * scale)
                cg.scaleBy(x: scale, y: scale)
                cg.translateBy(x: -source.minX, y: -source.minY)
                PetRenderer.draw(pet, pose: pose)
                cg.restoreGState()
            }
        }
        try? png?.write(to: URL(fileURLWithPath: path))
    }

    private static func drawIcon(_ pet: Pet, cg: CGContext) {
        let tile = CGRect(x: 100, y: 92, width: 824, height: 824)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: NSColor(white: 0, alpha: 0.35).cgColor)
        cg.addPath(shape)
        cg.setFillColor(NSColor.white.cgColor)
        cg.fillPath()
        cg.restoreGState()

        cg.saveGState()
        cg.addPath(shape)
        cg.clip()
        // Flipped context: the warm color sits at the top, the deeper one at the bottom.
        let colors = [NSColor(srgbRed: 1.00, green: 0.86, blue: 0.62, alpha: 1).cgColor,
                      NSColor(srgbRed: 0.98, green: 0.62, blue: 0.45, alpha: 1).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: tile.minY), end: CGPoint(x: 0, y: tile.maxY), options: [])
        }
        // A soft floor under the pet.
        cg.setFillColor(NSColor(white: 0, alpha: 0.10).cgColor)
        cg.fillEllipse(in: CGRect(x: 262, y: 748, width: 500, height: 70))

        // The art sits in the lower part of its canvas: the headroom above it is left out.
        let canvas = PetRenderer.canvas
        let source = CGRect(x: 0, y: PetRenderer.headroom, width: canvas.width, height: canvas.height - PetRenderer.headroom)
        let scale: CGFloat = 640 / source.width
        cg.translateBy(x: 512 - source.width * scale / 2, y: 800 - source.height * scale)
        cg.scaleBy(x: scale, y: scale)
        cg.translateBy(x: -source.minX, y: -source.minY)
        var pose = Pose()
        pose.look = CGPoint(x: 0, y: 0.2)
        PetRenderer.draw(pet, pose: pose)
        cg.restoreGState()
    }

    /// Renders into a transparent bitmap with a flipped (top-left origin) context.
    private static func bitmap(size: CGSize, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let base = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let cg = base.cgContext
        cg.translateBy(x: 0, y: size.height)
        cg.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        draw(cg)
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage
    }

    /// Renders into a transparent bitmap with a flipped (top-left origin) context and returns PNG data.
    private static func image(size: CGSize, _ draw: (CGContext) -> Void) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let base = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        let cg = base.cgContext
        cg.translateBy(x: 0, y: size.height)
        cg.scaleBy(x: 1, y: -1)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
        draw(cg)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
