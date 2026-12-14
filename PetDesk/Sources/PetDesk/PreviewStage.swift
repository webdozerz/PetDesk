import AppKit
import SwiftUI

/// Reactions the preview can act out on demand.
enum PreviewDemo {
    case hello, combo, mac, flow, copy, music, call, password, agents, task, meeting, season(Season), gift
    case age(PetLife.Stage), say(String)
}

/// A live pet for the settings window: its own brain, so demos never touch the pet on the desktop.
/// Eyes follow the pointer, a click boops, stroking pets it.
final class PreviewStageView: NSView {
    enum Background: String, CaseIterable, Identifiable {
        case light, dark, clear
        var id: String { rawValue }
        var title: String {
            switch self {
            case .light: String(localized: "Светлый")
            case .dark: String(localized: "Тёмный")
            case .clear: String(localized: "Без фона")
            }
        }
    }

    var pet: Pet = PetLibrary.loadAll()[0] { didSet { brain.catHabits = pet.catHabits; needsDisplay = true } }
    var background: Background = .light { didSet { needsDisplay = true } }
    /// No background at all: the pet stands on whatever is behind the view.
    var transparent = false { didSet { needsDisplay = true } }
    /// The chosen size on the desktop: large fills the stage, smaller sizes stand smaller.
    var sizeScale: CGFloat = 1 { didSet { needsDisplay = true } }
    var vitals = Vitals() { didSet { brain.vitals = vitals } }
    var season: Season? { didSet { if !trying { brain.season = season } } }

    private var brain = PetBrain()
    private var pose = Pose()
    private var timer: Timer?
    private var pending: [DispatchWorkItem] = []
    private var lastMouse: CGPoint?
    /// A holiday picked in "try on" stays until the next demo.
    private var trying = false

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 300, height: 320))
        brain = makeBrain()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    required init?(coder: NSCoder) { fatalError() }
    deinit { timer?.invalidate() }

    override var isFlipped: Bool { true }

    private func makeBrain() -> PetBrain {
        let b = PetBrain()
        b.catHabits = pet.catHabits
        b.vitals = vitals
        b.season = season
        b.sleepAfter = .infinity
        return b
    }

    // MARK: - Drawing

    /// Stage scale: the large pet fills the view; the effect margins may go past the edges.
    private var fit: CGFloat {
        min(bounds.width / PetRenderer.canvas.width, bounds.height / (PetRenderer.canvas.height + 24)) * 0.98
    }
    private var petScale: CGFloat { fit * sizeScale / PetSize.large.scale }
    /// Where the stage's origin (top-left of the effects margin) goes, pet standing at the bottom center.
    private var origin: CGPoint {
        let s = petScale
        return CGPoint(x: bounds.midX - (PetRenderer.margin.side + PetRenderer.canvas.width / 2) * s,
                       y: bounds.maxY - 14 - (PetRenderer.margin.top + PetRenderer.canvas.height) * s)
    }

    private func tick() {
        guard let window, window.isVisible, window.occlusionState.contains(.visible) else { return }
        let s = petScale, o = origin
        let headInView = CGPoint(x: o.x + (PetRenderer.margin.side + 80) * s,
                                 y: o.y + (PetRenderer.margin.top + PetRenderer.headroom + 60) * s)
        let headOnScreen = window.convertPoint(toScreen: convert(headInView, to: nil))
        let mouse = NSEvent.mouseLocation
        // Points on the desktop pet are window points; keep the same feel at this scale.
        let pointer = CGPoint(x: (mouse.x - headOnScreen.x) / max(s, 0.1), y: (mouse.y - headOnScreen.y) / max(s, 0.1))
        pose = brain.pose(pointer: pointer, systemIdle: 0)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds
        switch transparent ? nil : background {
        case nil: break
        case .light:
            NSColor(white: 0.9, alpha: 1).setFill()
            r.fill()
        case .dark:
            NSColor(hex: "#2E3A4F").setFill()
            r.fill()
        case .clear:
            // Checkerboard, like an image editor's transparency.
            NSColor(white: 0.97, alpha: 1).setFill()
            r.fill()
            NSColor(white: 0.88, alpha: 1).setFill()
            let cell: CGFloat = 12
            for row in 0...Int(r.height / cell) {
                for col in 0...Int(r.width / cell) where (row + col) % 2 == 0 {
                    CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell).fill()
                }
            }
        }
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.saveGState()
        let o = origin, s = petScale
        cg.translateBy(x: o.x, y: o.y)
        cg.scaleBy(x: s, y: s)
        cg.translateBy(x: PetRenderer.margin.side, y: PetRenderer.margin.top)
        PetRenderer.drawScene(pet, pose: pose)
        cg.restoreGState()
    }

    // MARK: - Touch

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let last = lastMouse { brain.stroked(by: hypot(p.x - last.x, p.y - last.y) / max(petScale, 0.1)) }
        lastMouse = p
    }

    override func mouseExited(with event: NSEvent) { lastMouse = nil }
    override func mouseDown(with event: NSEvent) { brain.booped() }

    // MARK: - Demos

    func play(_ demo: PreviewDemo) {
        pending.forEach { $0.cancel() }
        pending = []
        trying = false
        brain = makeBrain()
        let b = brain
        func at(_ delay: TimeInterval, _ step: @escaping () -> Void) {
            let item = DispatchWorkItem { [weak self] in
                guard let self, self.brain === b else { return }
                step()
            }
            pending.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
        switch demo {
        case .hello:
            b.summoned()
        case .combo:
            var left = false
            for i in 0..<110 { at(Double(i) * 0.085) { left.toggle(); b.keyPressed(leftHand: left) } }
        case .mac:
            b.dozeOff()
            at(1.6) { b.wakeUp() }
            at(3.6) { b.powerChanged(.init(level: 0.35, onAC: false)) }
            at(3.8) { b.powerChanged(.init(level: 0.35, onAC: true)) }
            at(6.0) { b.hot = true }
            at(9.0) { b.hot = false }
        case .flow:
            b.inFlow = true
            at(6) { b.inFlow = false; b.flowEnded(after: 42 * 60) }
        case .copy:
            for i in 0..<4 { at(Double(i) * 0.85) { b.copied() } }
        case .music:
            b.musicPlaying = true
            at(7) { b.musicPlaying = false }
        case .call:
            var left = false
            for i in 0..<20 { at(Double(i) * 0.12) { left.toggle(); b.keyPressed(leftHand: left) } }
            at(0.6) { b.onCall = true }
            at(5) { b.onCall = false }
        case .password:
            b.passwordGuard = true
            var left = false
            for i in 0..<25 { at(Double(i) * 0.13) { left.toggle(); b.keyPressed(leftHand: left) } }
            at(4) { b.passwordGuard = false }
        case .agents:
            for (delay, word) in [(0.0, "working"), (3.0, "waiting"), (5.5, "working"), (7.5, "done")] {
                at(delay) { b.agentUpdate(AgentBoard.Update(id: "demo", source: "claude", state: AgentBoard.State(word: word))) }
            }
        case .task:
            b.taskFinished(TaskResult(ok: true, name: "npm", seconds: 42))
            at(3) { b.taskFinished(TaskResult(ok: false, name: "cargo", seconds: 95)) }
        case .meeting:
            b.meeting = (String(localized: "Созвон с командой"), Date().addingTimeInterval(4 * 60 + 30), true)
            at(4) { b.meeting = (String(localized: "Созвон с командой"), Date(), true) }
            at(8) { b.meeting = nil }
        case .season(let s):
            trying = true
            b.season = s
            if let text = s.greeting(at: Date()) { at(0.3) { b.say(text) } }
        case .gift:
            b.gift = true
            at(2) { b.openGift(.allCases.randomElement()!) }
        case .age(let stage):
            var grown = vitals
            grown.stage = stage
            b.vitals = grown
            b.grewUp(to: stage)
        case .say(let text):
            b.say(text)
        }
    }
}

struct PreviewStage: NSViewRepresentable {
    let view: PreviewStageView
    func makeNSView(context: Context) -> PreviewStageView { view }
    func updateNSView(_ nsView: PreviewStageView, context: Context) {}
}
