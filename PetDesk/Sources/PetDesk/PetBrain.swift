import AppKit

/// What the brain needs from `PetLife` each frame.
struct Vitals {
    var stage: PetLife.Stage = .adult
    var form: PetLife.Form?
    var mood = 0.7
    var energy = 1.0
    var workStreak: TimeInterval = 0
}

/// Turns events (keys, password mode, petting, idle time, the Mac, AI agents) into a `Pose` for each frame.
final class PetBrain {
    var passwordGuard = false
    /// Seconds without any input before the pet falls asleep.
    var sleepAfter: TimeInterval = 120
    /// Typing streak: combo counter, sparks and fire.
    var streakEnabled = true
    /// Reactions to wake, lock, charger, battery and heat.
    var macReactions = true
    var agentsEnabled = true
    /// Reactions to finished terminal commands, CI and deploys (`petdesk://task`).
    var tasksEnabled = true
    /// Mood, energy and growth from `LifeKeeper`; `nil` when the feature is off (a grown, rested pet).
    var vitals: Vitals?
    /// Things that change the pet's mood: petting, rage clicks, finished tasks and agents.
    var onLifeEvent: ((PetLife.Event) -> Void)?
    /// A click on the pet itself: it counts towards growth.
    var onTap: (() -> Void)?
    /// A microphone or camera is busy: no jumps, sparks, confetti or drumming, just a quiet "shh".
    var onCall = false {
        didSet { if onCall && !oldValue { hushAt = now } }
    }
    /// Longest streak so far; `onNewRecord` fires when it is beaten.
    var bestCombo = 0
    var onNewRecord: ((Int) -> Void)?
    let agents = AgentBoard()

    /// Replaceable for offline rendering.
    var clock: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    private var now: TimeInterval { clock() }

    private var leftHitAt: TimeInterval = -10
    private var rightHitAt: TimeInterval = -10
    private var lastActivity: TimeInterval
    private var blinkAt: TimeInterval = 0
    private var nextBlink: TimeInterval
    private var happyUntil: TimeInterval = -10
    private var cheerUntil: TimeInterval = -10
    private var strokeDistance: CGFloat = 0
    private var lastStrokeAt: TimeInterval = -10
    private var lastHeartAt: TimeInterval = -10
    private var hearts: [(x: CGFloat, born: TimeInterval)] = []
    private var particles: [Particle] = []
    private var labels: [FloatLabel] = []

    // Smoothed values
    private var cover: CGFloat = 0
    private var sleep: CGFloat = 0
    private var happy: CGFloat = 0
    private var look = CGPoint.zero
    private var lastKeyAt: TimeInterval = -10
    private var lastKeyLeft = false
    private var lastPointer = CGPoint.zero
    private var pointerMovedAt: TimeInterval = -10
    private var lastFrame: TimeInterval
    /// The tail sways by phase, so changing its speed never makes it jump.
    private var tailPhase: CGFloat = 0
    private var tailSpeed: CGFloat = 1.3
    private var breathPhase: CGFloat = 0
    // Small life: ear flicks, ears up or down with the mood, a tongue blep while typing
    private var twitchAt: TimeInterval = -10
    private var twitchSide: CGFloat = 1
    private var nextTwitch: TimeInterval = 0
    private var earPerk: CGFloat = 0
    private var blepUntil: TimeInterval = -10
    private var surpriseAt: TimeInterval = -10
    private var squeezeUntil: TimeInterval = -10
    private var nextBlep: TimeInterval = 0

    // Cat habits: kneading, a slow blink, a head tilt, purring, wide pupils
    /// Set for pets with `catHabits`.
    var catHabits = false
    private var kneadStart: TimeInterval = -10
    private var kneadUntil: TimeInterval = -10
    private var nextKnead: TimeInterval = 0
    private var slowBlinkAt: TimeInterval = -10
    private var nextSlowBlink: TimeInterval = 0
    private var purr: CGFloat = 0
    private var nextPurrMark: TimeInterval = 0
    private var dilate: CGFloat = 0
    /// The paw with the held file reaches out to a cursor nearby.
    private var offer: CGFloat = 0

    // Typing streak
    private static let comboGap: TimeInterval = 2
    private static let comboShownFrom = 20
    private var keyTimes: [TimeInterval] = []
    private var combo = 0
    private var shownCombo = 0
    private var comboBumpAt: TimeInterval = -10
    private var comboEndedAt: TimeInterval = -10
    private var nextMilestone = 50
    private var heat: CGFloat = 0
    private var peakHeat: CGFloat = 0
    private var sweatUntil: TimeInterval = -10

    // Hops: clicks in a burst, boops, good news
    private var clickTimes: [TimeInterval] = []
    private var excitedUntil: TimeInterval = -10
    private var hopY: CGFloat = 0
    private var hopV: CGFloat = 0
    private var stretch: CGFloat = 0

    // The Mac
    private var dozing = false
    private var wakeAt: TimeInterval = -100
    private var wakeSparkled = true
    private(set) var power: MacWatcher.Power?
    var hot = false
    private var nextSweatDrop: TimeInterval = 0

    // AI agents
    private var drumStart: TimeInterval = -10
    private var drumUntil: TimeInterval = -10
    private var lastDrumBeat = -1
    private var nextDrumReminder: TimeInterval = .infinity

    // Terminal commands
    private var slumpUntil: TimeInterval = -10

    // Commands (Shortcuts, scripts)
    private var speech: (text: String, at: TimeInterval, until: TimeInterval)?
    private var napUntil: TimeInterval = -10
    private var danceStart: TimeInterval = -10
    private var danceUntil: TimeInterval = -10
    private var lastDanceBeat = -1

    // Flow: long steady typing; a calm aura, no fuss
    var inFlow = false
    private var flow: CGFloat = 0

    // Music: the Mac plays sound, the pet grooves along
    var musicPlaying = false
    private var groove: CGFloat = 0
    private var nextMusicNote: TimeInterval = 0

    // Holidays and the daily gift
    var season: Season?
    var gift = false
    var glowToday = false
    private var nextFirework: TimeInterval = 0

    // Calendar
    /// The meeting the pet holds a sign for; set by the app from `CalendarWatcher`.
    var meeting: (title: String, start: Date, hasLink: Bool)? {
        didSet {
            guard let meeting, meeting.start != oldValue?.start || meeting.title != oldValue?.title else { return }
            meetingAt = now
            lastActivity = meetingAt
            dozing = false
            napUntil = -10
            surpriseAt = meetingAt
            jump(120)
        }
    }
    private var meetingAt: TimeInterval = -10

    // File shelf
    var shelfHover = false
    var shelf: (icon: NSImage, count: Int)?
    private var shelfPopAt: TimeInterval = -10
    private var copyAt: TimeInterval = -10
    private var copies: [TimeInterval] = []
    private var hoverAmount: CGFloat = 0

    // Mood and energy
    private var rageTimes: [TimeInterval] = []
    private var scaredUntil: TimeInterval = -10
    private var lastRageAt: TimeInterval = -10
    private var yawnAt: TimeInterval = -10
    private var nextYawn: TimeInterval = 0
    private var nextBreakHint: TimeInterval = 0
    private var drowsy: CGFloat = 0

    // Video call
    private var hush: CGFloat = 0
    private var hushAt: TimeInterval = -10

    init() {
        let t = ProcessInfo.processInfo.systemUptime
        lastActivity = t
        nextBlink = t + 2
        lastFrame = t
    }

    /// Restart timers from the current clock (after swapping `clock`).
    func resetClock() {
        let t = now
        lastActivity = t
        nextBlink = t + 2
        lastFrame = t
    }

    // MARK: - Input

    func keyPressed(leftHand: Bool) {
        let t = now
        if leftHand { leftHitAt = t } else { rightHitAt = t }
        if streakEnabled { countStreak(at: t, leftHand: leftHand) }
        lastKeyAt = t
        lastKeyLeft = leftHand
        lastActivity = t
        agents.acknowledgeDone(now: t)
    }

    func mouseClicked() {
        let t = now
        rightHitAt = t
        lastActivity = t
        // Furious clicking (7+ a second for two seconds) scares the pet instead of exciting it.
        rageTimes.append(t)
        rageTimes.removeAll { t - $0 > 2.0 }
        if rageTimes.count >= 14 {
            if t > scaredUntil {
                surpriseAt = t
                label("!!", x: 80, y: 18, color: NSColor(hex: "#FF4D5E"), size: 18, at: t)
            }
            scaredUntil = t + 1.5
            excitedUntil = -10
            if t - lastRageAt > 5 { lastRageAt = t; onLifeEvent?(.rageClicks) }
            return
        }
        // A burst of clicks gets the pet excited: it bounces along to every click.
        clickTimes.append(t)
        clickTimes.removeAll { t - $0 > 1.0 }
        if clickTimes.count >= 4 && t > scaredUntil {
            if t > excitedUntil { surpriseAt = t }
            if t > excitedUntil { label("!", x: 80, y: 18, color: NSColor(hex: "#FFC93C"), size: 18, at: t) }
            excitedUntil = t + 1.4
            jump(125)
            let notes = ["♪", "♫", "♬"]
            particles.append(Particle(kind: .note, x: CGFloat.random(in: 30...130), y: 40,
                                      vx: CGFloat.random(in: -25...25), vy: CGFloat.random(in: -70 ... -45),
                                      born: t, life: 1.1, color: Self.noteColors.randomElement()!,
                                      size: CGFloat.random(in: 1...1.35), text: notes.randomElement()!))
        }
    }

    /// A click on the pet itself (no drag): a little hop and stars.
    func booped() {
        onTap?()
        let t = now
        lastActivity = t
        squeezeUntil = t + 0.5
        jump(95)
        burst(.star, count: 5, x: 80, y: 60, speed: 90...150, life: 0.7, at: t)
    }

    /// Mouse moved over the pet without a button pressed.
    func stroked(by distance: CGFloat) {
        let t = now
        if t - lastStrokeAt > 0.6 { strokeDistance = 0 }
        lastStrokeAt = t
        strokeDistance += distance
        lastActivity = t
        if strokeDistance > 140 {
            // One petting session is one mood bump, however long it lasts.
            if t > happyUntil + 3 { onLifeEvent?(.petted) }
            happyUntil = t + 1.6
        }
    }

    // MARK: - The Mac

    /// Screen locked or the Mac goes to sleep.
    func dozeOff() {
        dozing = macReactions
    }

    /// Back at the Mac: a sleepy blink, a big stretch, then sparkles.
    func wakeUp() {
        let t = now
        let wasDozing = dozing
        dozing = false
        lastActivity = t
        guard macReactions, wasDozing || t - wakeAt > 30, t - wakeAt > 6 else { return }
        wakeAt = t
        wakeSparkled = false
        sleep = 1
    }

    func powerChanged(_ next: MacWatcher.Power?) {
        let plugged = power?.onAC == false && next?.onAC == true
        power = next
        if plugged && macReactions { chargerConnected() }
    }

    func chargerConnected() {
        let t = now
        lastActivity = t
        dozing = false
        cheerUntil = t + 1.4
        surpriseAt = t
        jump(140)
        particles.append(Particle(kind: .bolt, x: 80, y: 14, born: t, life: 1.6, size: 1.2))
        burst(.spark, count: 12, x: 80, y: 18, speed: 120...220, life: 0.6, at: t)
    }

    // MARK: - AI agents

    func agentUpdate(_ update: AgentBoard.Update) {
        let t = now
        let old = agents.apply(update, now: t)
        guard agentsEnabled, let state = update.state, state != old else { return }
        switch state {
        case .done:
            lastActivity = t
            onLifeEvent?(.agentDone)
            cheerUntil = t + 1.6
            jump(110)
            burst(.confetti, count: 22, x: 142, y: -12, speed: 70...170, life: 1.6, at: t)
        case .waiting:
            lastActivity = t
            surpriseAt = t
            startDrumming(for: 2.4, at: t)
            nextDrumReminder = t + 25
        case .working:
            break
        }
    }

    // MARK: - Terminal commands, CI, deploys

    /// Success: a cheer, a hop and confetti. Failure: the pet slumps with eyes squeezed shut and a sweat drop.
    func taskFinished(_ result: TaskResult) {
        guard tasksEnabled else { return }
        let t = now
        lastActivity = t
        dozing = false
        let name = result.name.isEmpty ? "" : " \(result.name)"
        onLifeEvent?(result.ok ? .taskOk : .taskFailed)
        if result.ok {
            cheerUntil = t + 1.5
            jump(115)
            burst(.confetti, count: 18, x: 80, y: 6, speed: 70...170, life: 1.4, at: t)
            label("✓\(name)", x: 80, y: 22, color: NSColor(hex: "#2FBF71"), size: 15, at: t)
        } else {
            surpriseAt = t
            squeezeUntil = t + 1.8
            slumpUntil = t + 2.2
            sweatUntil = t + 2.4
            label("✗\(name)", x: 80, y: 22, color: NSColor(hex: "#FF4D5E"), size: 15, at: t)
        }
    }

    // MARK: - Commands from Shortcuts and scripts

    /// A speech bubble; longer phrases stay longer (3–10 s).
    func say(_ text: String) {
        let t = now
        lastActivity = t
        dozing = false
        napUntil = -10
        speech = (text, t, t + min(10, 3 + Double(text.count) * 0.08))
        jump(70)
    }

    /// Called up: the pet pops in, happy to be summoned.
    func summoned() {
        let t = now
        lastActivity = t
        dozing = false
        napUntil = -10
        surpriseAt = t
        cheerUntil = t + 1.2
        jump(140)
        burst(.star, count: 8, x: 80, y: 50, speed: 90...160, life: 0.8, at: t)
    }

    func react(_ reaction: PetCommand.Reaction) {
        let t = now
        lastActivity = t
        if reaction != .sleep { dozing = false; napUntil = -10 }
        switch reaction {
        case .joy:
            cheerUntil = t + 1.6
            jump(120)
            burst(.confetti, count: 20, x: 80, y: 6, speed: 70...170, life: 1.4, at: t)
        case .sad:
            slumpUntil = t + 3
            sweatUntil = t + 2.6
        case .surprise:
            surpriseAt = t
            jump(90)
            label("!", x: 80, y: 18, color: NSColor(hex: "#FFC93C"), size: 20, at: t)
        case .love:
            happyUntil = t + 2.5
        case .sleep:
            napUntil = t + 10
        case .dance:
            danceStart = t
            danceUntil = t + 4
            lastDanceBeat = -1
        }
    }

    // MARK: - File shelf

    /// Files were dropped on the pet: it catches them.
    func shelfReceived(_ count: Int) {
        let t = now
        lastActivity = t
        dozing = false
        shelfPopAt = t
        squeezeUntil = t + 0.4
        jump(80)
        label("+\(count)", x: 128, y: 92, color: NSColor(hex: "#5DA9FF"), size: 15, at: t)
    }

    /// Files were dragged off the pet and dropped somewhere.
    func shelfGaveAway() {
        let t = now
        lastActivity = t
        happyUntil = max(happyUntil, t + 0.8)
    }

    // MARK: - Copying

    /// Something was copied: a sheet flies in and the pet catches it. A quick series gets a counter.
    func copied() {
        let t = now
        guard !passwordGuard else { return }
        copies = copies.filter { t - $0 < 8 } + [t]
        // While a sheet is still flying, just count; on a call stay quiet.
        guard !onCall, t - copyAt > 0.7 else { return }
        copyAt = t
        lastActivity = t
        dozing = false
        if copies.count >= 3 {
            labels.removeAll { $0.text.hasPrefix("×") }
            label("×\(copies.count)", x: 132, y: 70, color: NSColor(hex: "#5DA9FF"), size: 14, at: t)
        }
    }

    // MARK: - Holidays, gift

    func openGift(_ surprise: Surprise) {
        let t = now
        lastActivity = t
        dozing = false
        gift = false
        cheerUntil = t + 1.5
        jump(130)
        burst(.confetti, count: 26, x: 24, y: 120, speed: 80...200, life: 1.6, at: t)
        switch surprise {
        case .compliment: say(Surprise.compliments.randomElement()!)
        case .dance:
            react(.dance)
            label(String(localized: "Ура!"), x: 80, y: 18, color: NSColor(hex: "#FFC93C"), size: 16, at: t)
        case .glow:
            glowToday = true
            say(String(localized: "Сегодня я сияю ✨"))
        case .hearts:
            react(.love)
            onLifeEvent?(.petted)
            say(String(localized: "Это тебе ♥"))
        }
    }

    // MARK: - Flow

    /// Flow ended: after a long one, a quiet "well done".
    func flowEnded(after seconds: TimeInterval) {
        guard seconds >= 15 * 60 else { return }
        let t = now
        cheerUntil = t + 1.4
        burst(.star, count: 8, x: 80, y: 50, speed: 60...120, life: 0.9, at: t)
        label(String(localized: "\(Int(seconds / 60)) мин в потоке"), x: 80, y: 20, color: NSColor(hex: "#4DD4AC"), size: 14, at: t)
    }

    // MARK: - Growing up, breaks

    func grewUp(to stage: PetLife.Stage) {
        let t = now
        lastActivity = t
        dozing = false
        cheerUntil = t + 2
        surpriseAt = t
        jump(150)
        burst(.star, count: 14, x: 80, y: 50, speed: 100...200, life: 1.1, at: t)
        burst(.confetti, count: 20, x: 80, y: 0, speed: 80...180, life: 1.6, at: t)
        label(stage == .adult ? String(localized: "Вырос!") : String(localized: "Подрос!"), x: 80, y: 16, color: NSColor(hex: "#FFC93C"), size: 16, at: t)
    }

    /// Back from a real break: the pet is glad to see you.
    func breakEnded() {
        let t = now
        lastActivity = t
        happyUntil = t + 2
        jump(90)
        label("♥", x: 80, y: 22, color: NSColor(hex: "#FF5D82"), size: 18, at: t)
    }

    private func startDrumming(for duration: TimeInterval, at t: TimeInterval) {
        drumStart = t
        drumUntil = t + duration
        lastDrumBeat = -1
    }

    // MARK: - Frame

    /// True when something is moving, so the view can drop to a lower frame rate otherwise.
    var isAnimating: Bool {
        let t = now
        return t - max(leftHitAt, rightHitAt) < 0.5 || t < happyUntil + 1.2 || !hearts.isEmpty
            || abs(cover - (passwordGuard ? 1 : 0)) > 0.01 || abs(happy) > 0.01
            || !particles.isEmpty || !labels.isEmpty || heat > 0.01 || hopY > 0 || abs(stretch) > 0.01
            || t - comboEndedAt < 1.5 || t < sweatUntil || t < drumUntil || t - wakeAt < 3
            || abs(hush - (onCall ? 1 : 0)) > 0.01 || t - hushAt < 1 || t < slumpUntil + 0.5
            || t < scaredUntil || t - yawnAt < 2
            || abs(hoverAmount - (shelfHover ? 1 : 0)) > 0.01 || t - shelfPopAt < 0.6 || t - copyAt < 1.1
            || t < danceUntil || (speech.map { t < $0.until + 0.4 } ?? false) || t - meetingAt < 0.6
            || groove > 0.01 || musicPlaying || abs(flow - (inFlow ? 1 : 0)) > 0.01
            || season == .newYearNight
            || t < kneadUntil + 0.3 || t - slowBlinkAt < 2.3 || purr > 0.01 || t - curiousAt < 1.9
            || abs(offer - wantOffer) > 0.01 || offer > 0.01
    }

    /// When the pet last heard news (a surprise or something copied): a cat tilts its head at it.
    private var curiousAt: TimeInterval { catHabits ? max(surpriseAt, copyAt) : -10 }
    private var wantOffer: CGFloat = 0

    /// `pointer` is the mouse position relative to the pet's head, in points, y up.
    func pose(pointer: CGPoint, systemIdle: TimeInterval) -> Pose {
        let t = now
        let dt = CGFloat(min(max(t - lastFrame, 0), 0.1))
        lastFrame = t

        if combo > 0 && t - lastKeyAt > Self.comboGap { finishCombo(at: t) }
        agents.prune(now: t)
        let agent = agentsEnabled ? agents.summary(now: t) : nil

        // Waking up: eyes stay shut for a moment, then a long stretch.
        let wakeAge = t - wakeAt
        let waking = wakeAge < 2.6
        if !wakeSparkled && wakeAge > 2.3 {
            wakeSparkled = true
            burst(.star, count: 6, x: 80, y: 40, speed: 70...130, life: 0.8, at: t)
        }

        let lowBattery = macReactions && power.map { !$0.onAC && $0.level <= 0.15 } == true
        let sleepDelay = lowBattery ? min(sleepAfter, 45) : sleepAfter
        let idle = min(t - lastActivity, systemIdle)
        // Music keeps the pet awake while you listen away from the keyboard.
        let listening = musicPlaying && !onCall
        let wantSleep: CGFloat = !passwordGuard && (dozing || t < napUntil || (idle > sleepDelay && !listening) || (waking && wakeAge < 0.9)) ? 1 : 0
        let wantHappy: CGFloat = (t < happyUntil || t < cheerUntil) && !passwordGuard ? 1 : 0
        if wantHappy > 0 { sleep = 0 }

        approach(&cover, passwordGuard ? 1 : 0, rate: 14, dt)
        approach(&sleep, wantSleep, rate: wantSleep > 0 ? 1.5 : 10, dt)
        approach(&happy, wantHappy, rate: 10, dt)

        // Typing speed over the last two seconds heats up the keyboard.
        keyTimes.removeAll { t - $0 > 2 }
        let rate = CGFloat(keyTimes.count) / 2
        let wantHeat = streakEnabled && !onCall ? min(max((rate - 3.5) / 5, 0), 1) : 0
        approach(&heat, wantHeat, rate: wantHeat > heat ? 4 : 1.2, dt)
        peakHeat = max(peakHeat, heat)

        // Holding a file, the pet reaches it out to a cursor that comes close.
        let pointerNear = hypot(pointer.x, pointer.y) < 150
        wantOffer = shelf != nil && meeting == nil && !passwordGuard && sleep < 0.5 && !shelfHover
            && pointerNear && t - lastKeyAt > 1.2 && t >= drumUntil && t >= danceUntil ? 1 : 0
        approach(&offer, wantOffer, rate: 7, dt)

        // Gaze: down at the keys while typing, after the pointer while it moves,
        // at the agent's bubble now and then, otherwise relaxed and slightly down.
        if hypot(pointer.x - lastPointer.x, pointer.y - lastPointer.y) > 2 { pointerMovedAt = t }
        lastPointer = pointer
        let target: CGPoint
        if waking && wakeAge > 0.9 {
            target = CGPoint(x: 0, y: -0.7)
        } else if t - lastKeyAt < 1.5 && lastKeyAt > pointerMovedAt {
            target = CGPoint(x: lastKeyLeft ? -0.3 : 0.3, y: 0.9)
        } else if t - pointerMovedAt < 2.5 || offer > 0.5 || (catHabits && pointerNear) {
            target = CGPoint(x: clamp(pointer.x / 220), y: clamp(-pointer.y / 220))
        } else if agent?.state == .working && sin(t * 0.5) > 0.4 {
            target = CGPoint(x: 0.8, y: -0.6)
        } else if agent?.state == .waiting {
            target = .zero
        } else {
            target = CGPoint(x: 0, y: 0.35)
        }
        let speed = min(1, dt * 6)
        look.x += (target.x - look.x) * speed
        look.y += (target.y - look.y) * speed

        // Blinking every 2.5–6 s.
        if t >= nextBlink {
            blinkAt = t
            nextBlink = t + Double.random(in: 2.5...6)
        }
        let blinkPhase = (t - blinkAt) / 0.16
        let blink: CGFloat = blinkPhase < 1 ? CGFloat(sin(blinkPhase * .pi)) : 0

        // Hearts while being petted.
        // New Year's night: fireworks.
        if season == .newYearNight && !onCall && t >= nextFirework {
            nextFirework = t + Double.random(in: 0.6...1.2)
            let x = CGFloat.random(in: 0...160), y = CGFloat.random(in: -30...20)
            burst(.spark, count: 16, x: x, y: y, speed: 90...170, life: 0.8, at: t)
            burst(.confetti, count: 8, x: x, y: y, speed: 40...110, life: 1.1, at: t)
        }

        // Flow fades in slowly, so it never startles you mid-thought.
        approach(&flow, inFlow && !passwordGuard ? 1 : 0, rate: inFlow ? 0.4 : 1.5, dt)

        // Music: a steady sway; a note now and then while you are not typing.
        approach(&groove, listening && !passwordGuard && sleep < 0.5 ? 1 : 0, rate: 2, dt)
        if groove > 0.5 && t >= nextMusicNote {
            nextMusicNote = t + Double.random(in: 1.8...3.2)
            if t - lastKeyAt > 1.5 {
                let left = Bool.random()
                particles.append(Particle(kind: .note, x: left ? 26 : 134, y: 46,
                                          vx: left ? -12 : 12, vy: -45, born: t, life: 1.4,
                                          color: Self.noteColors.randomElement()!, size: 1.1,
                                          text: ["♪", "♫", "♬"].randomElement()!))
            }
        }

        // Dancing: a hop and a note on every beat, paws alternating.
        if t < danceUntil && !passwordGuard {
            let beat = Int((t - danceStart) / 0.42)
            if beat != lastDanceBeat {
                lastDanceBeat = beat
                jump(110)
                if beat % 2 == 0 { leftHitAt = t } else { rightHitAt = t }
                if !onCall {
                    particles.append(Particle(kind: .note, x: beat % 2 == 0 ? 30 : 130, y: 40,
                                              vx: CGFloat.random(in: -20...20), vy: -60, born: t, life: 1.1,
                                              color: Self.noteColors.randomElement()!, size: 1.2,
                                              text: ["♪", "♫", "♬"].randomElement()!))
                }
            }
        }
        if t < happyUntil && !passwordGuard && t - lastHeartAt > 0.35 {
            lastHeartAt = t
            hearts.append((x: CGFloat.random(in: 50...110), born: t))
        }
        hearts.removeAll { t - $0.born > 1.2 }

        // An agent waits for an answer: drum on the keys, again every 25 s.
        if agent?.state == .waiting, t > nextDrumReminder {
            startDrumming(for: 1.6, at: t)
            nextDrumReminder = t + 25
        } else if agent?.state != .waiting {
            nextDrumReminder = .infinity
        }
        if t < drumUntil && !passwordGuard && !onCall {
            let beat = Int((t - drumStart) / 0.16)
            if beat != lastDrumBeat {
                lastDrumBeat = beat
                if beat % 2 == 0 { leftHitAt = t } else { rightHitAt = t }
            }
        }

        // Too hot: sweat drops roll off now and then.
        if macReactions && hot && sleep < 0.5 && !onCall && t > nextSweatDrop {
            nextSweatDrop = t + Double.random(in: 1.4...2.4)
            let right = Bool.random()
            particles.append(Particle(kind: .drop, x: right ? 122 : 38, y: 66, vx: right ? 30 : -30, vy: -40,
                                      born: t, life: 0.9, size: 1))
        }

        // Tired: heavy lids, a yawn now and then; after a long stretch of work, a hint to take a break.
        let energy = CGFloat(vitals?.energy ?? 1)
        approach(&drowsy, energy < 0.35 && sleep < 0.5 ? (0.35 - energy) / 0.35 : 0, rate: 1, dt)
        if drowsy > 0.3 && t >= nextYawn && !onCall && !passwordGuard && sleep < 0.5 {
            if nextYawn > 0 { yawnAt = t }
            nextYawn = t + Double.random(in: 40...90)
        }
        if let v = vitals, v.workStreak > 75 * 60, v.energy < 0.5, t >= nextBreakHint, !onCall, !passwordGuard, sleep < 0.5 {
            yawnAt = t
            label(String(localized: "перерыв?"), x: 80, y: 20, color: NSColor(hex: "#7C6CF2"), size: 14, at: t)
            nextBreakHint = t + 20 * 60
        }
        let yawnAge = t - yawnAt

        updateHop(dt)
        if yawnAge < 1.6 {
            stretch = max(stretch, 0.4 * CGFloat(sin(yawnAge / 1.6 * .pi)))
        }
        if waking && wakeAge > 0.9 {
            // One long stretch up, then settle.
            let k = (wakeAge - 0.9) / 1.5
            stretch = 0.55 * CGFloat(sin(min(k, 1) * .pi))
        }
        // A failed command: slumped and squashed for a moment.
        if t < slumpUntil { stretch = min(stretch, -0.35) }
        advanceParticles(dt, at: t)
        // On a call nothing flies around the pet: whatever was spawned is dropped right away.
        approach(&hush, onCall ? 1 : 0, rate: onCall ? 6 : 10, dt)
        if onCall {
            particles.removeAll()
            labels.removeAll()
        }

        // Ears: a quick flick now and then; up when an agent waits or the pet is excited,
        // back when the keyboard is on fire, the eyes are covered or the pet sleeps.
        if t >= nextTwitch {
            twitchAt = t
            twitchSide = Bool.random() ? 1 : -1
            nextTwitch = t + Double.random(in: 3.5...9)
        }
        let twitchAge = (t - twitchAt) / 0.28
        let twitch: CGFloat = twitchAge < 1 && sleep < 0.5 ? CGFloat(sin(twitchAge * .pi * 2)) * twitchSide : 0
        let wantPerk: CGFloat
        if cover > 0.5 { wantPerk = -0.7 }
        else if t < slumpUntil || t < scaredUntil { wantPerk = -0.9 }
        else if shelfHover { wantPerk = 1 }
        else if groove > 0.5 { wantPerk = 0.4 }
        else if sleep > 0.5 { wantPerk = -0.5 }
        else if agent?.state == .waiting || t < excitedUntil || t < cheerUntil { wantPerk = 1 }
        else if heat > 0.6 { wantPerk = -0.6 }
        else if onCall { wantPerk = -0.3 }
        else if let mood = vitals?.mood, mood < 0.3 { wantPerk = -0.45 }
        else if let mood = vitals?.mood, mood > 0.8 { wantPerk = 0.25 }
        else { wantPerk = 0 }
        approach(&earPerk, wantPerk, rate: 6, dt)

        // A tongue blep now and then while concentrating on typing.
        let typingNow = t - lastKeyAt < 1
        if typingNow && t >= nextBlep && t > blepUntil + 1 {
            if nextBlep > 0 { blepUntil = t + 0.9 }
            nextBlep = t + Double.random(in: 7...15)
        }
        let blepAge = blepUntil - t
        let blep: CGFloat = blepAge > 0 && typingNow ? CGFloat(min(1, min(blepAge, 0.9 - blepAge) / 0.12)) : 0

        // Cat habits.
        var kneadLeft: CGFloat = 0, kneadRight: CGFloat = 0, tilt: CGFloat = 0, slowBlink: CGFloat = 0
        if catHabits {
            let calm = sleep < 0.3 && happy < 0.5 && cover < 0.1 && !onCall && t >= drumUntil && t >= danceUntil
            // Kneading the keyboard after a while without typing; a key press stops it.
            if nextKnead == 0 { nextKnead = t + Double.random(in: 15...30) }
            if lastKeyAt > kneadStart || !calm { kneadUntil = min(kneadUntil, t) }
            if calm && t >= nextKnead && t - lastKeyAt > 8 && offer < 0.1 {
                kneadStart = t
                kneadUntil = t + Double.random(in: 3...5)
                nextKnead = kneadUntil + Double.random(in: 30...70)
            }
            if t < kneadUntil + 0.3 {
                let fade = CGFloat(min(1, min(t - kneadStart, kneadUntil + 0.3 - t) / 0.3))
                let beat = CGFloat(sin((t - kneadStart) / 0.62 * .pi))
                kneadLeft = max(0, beat) * fade * 0.85
                kneadRight = max(0, -beat) * fade * 0.85
                slowBlink = fade            // blissful closed eyes
            }
            // A slow blink, the cat's "I trust you", at a cursor resting near the head.
            if calm && pointerNear && t - pointerMovedAt > 1.5 && t - lastKeyAt > 2 && t >= nextSlowBlink {
                if nextSlowBlink > 0 { slowBlinkAt = t }
                nextSlowBlink = t + Double.random(in: 5...9)
            }
            let blinkAge = t - slowBlinkAt
            if blinkAge < 2.2 {
                let k = blinkAge < 0.7 ? blinkAge / 0.7 : blinkAge < 1.4 ? 1 : 1 - (blinkAge - 1.4) / 0.8
                slowBlink = max(slowBlink, CGFloat(k * k * (3 - 2 * k)))
            }
            // A head tilt at news, to one side or the other.
            let curiousAge = t - curiousAt
            if curiousAge >= 0 && curiousAge < 1.8 && sleep < 0.5 {
                let side: CGFloat = Int(curiousAt * 10) % 2 == 0 ? 1 : -1
                tilt = side * CGFloat(sin(min(curiousAge / 1.8, 1) * .pi))
            }
            // Wide pupils for a cursor nearby, petting or a file on its way.
            approach(&dilate, pointerNear || happy > 0.5 || shelfHover ? 1 : 0, rate: 4, dt)
            // Purring while petted, with little "~" drifting up.
            approach(&purr, happy > 0.5 ? 1 : 0, rate: 3, dt)
            if purr > 0.5 && !onCall && t >= nextPurrMark {
                nextPurrMark = t + 0.55
                let left = Bool.random()
                particles.append(Particle(kind: .note, x: left ? 44 : 116, y: 78, vx: left ? -14 : 14, vy: -32,
                                          born: t, life: 1, color: NSColor(hex: "#C79BE8"), size: 1.15, text: "~"))
            }
        } else {
            dilate = 0
            purr = 0
        }

        var p = Pose()
        p.tilt = tilt
        p.slowBlink = slowBlink
        p.dilate = dilate
        p.purr = purr
        p.offer = offer
        p.earTwitch = twitch
        p.earPerk = earPerk
        p.blep = blep
        let surpriseAge = (t - surpriseAt) / 1.1
        if surpriseAge >= 0 && surpriseAge < 1 {
            p.surprise = CGFloat(surpriseAge < 0.12 ? surpriseAge / 0.12 : 1 - (surpriseAge - 0.12) / 0.88)
        }
        p.squeeze = t < squeezeUntil ? 1 : 0
        p.leftPaw = max(hit(t - leftHitAt), kneadLeft)
        p.rightPaw = max(hit(t - rightHitAt), kneadRight)
        p.cover = cover
        // A yawn: eyes shut and an "o" mouth.
        let yawn: CGFloat = yawnAge < 1.6 ? CGFloat(sin(yawnAge / 1.6 * .pi)) : 0
        p.blink = max(blink, yawn > 0.25 ? 1 : 0)
        p.drowsy = drowsy
        p.sleep = sleep
        p.happy = happy
        p.look = look
        breathPhase = (breathPhase + (2.4 - sleep * 0.8) * dt).truncatingRemainder(dividingBy: 2 * .pi)
        p.breath = sin(breathPhase)
        let calmTail = (1.3 + heat * 0.8) * (0.6 + CGFloat(vitals?.mood ?? 0.6) * 0.7) * (1 - drowsy * 0.4)
        let wantTail: CGFloat = onCall ? 0.7 : (happy > 0.5 || t < excitedUntil ? 5 : max(calmTail, groove * 3.2))
        approach(&tailSpeed, wantTail, rate: 3, dt)
        tailPhase = (tailPhase + tailSpeed * dt).truncatingRemainder(dividingBy: 2 * .pi)
        p.tail = sin(tailPhase)
        p.time = t
        p.hearts = hearts.map { (x: $0.x, age: CGFloat((t - $0.born) / 1.2)) }

        p.hop = hopY
        p.stretch = stretch
        p.heat = heat
        p.particles = particles
        p.labels = labels
        p.hush = hush
        p.flow = flow
        p.hat = season?.hat
        p.ambient = season?.ambient
        p.gift = gift
        p.glow = glowToday
        if groove > 0.01 {
            // One sway per beat at ~120 bpm, with a small bounce at each end; softer while typing.
            let beat = t * .pi * 2
            let amount = groove * (t - lastKeyAt < 1.5 ? 0.5 : 1)
            p.sway = CGFloat(sin(beat)) * amount
            p.stretch += CGFloat(abs(cos(beat))) * 0.12 * amount
            p.look.x = p.look.x * (1 - amount) + CGFloat(sin(beat)) * 0.5 * amount
        }
        approach(&hoverAmount, shelfHover ? 1 : 0, rate: 10, dt)
        if hoverAmount > 0.01 {
            // A file is dragged over the pet: eager, wide eyes, looking at it.
            p.surprise = max(p.surprise, hoverAmount * 0.7)
            p.look = CGPoint(x: 0.6, y: -0.2)
        }
        p.shelfHover = hoverAmount
        if let shelf {
            p.shelfIcon = shelf.icon
            p.shelfCount = shelf.count
            p.shelfPop = CGFloat(max(0, 1 - (t - shelfPopAt) / 0.4))
        }
        let copyAge = t - copyAt
        if copyAge < 1.1 {
            p.copyAge = copyAge
            // Eyes follow the sheet from the top right down to the paws.
            if copyAge < 0.55 { p.look = CGPoint(x: 0.9 - copyAge * 0.9, y: -0.6 + copyAge * 2.4) }
            else { p.look = CGPoint(x: 0.05, y: 0.7) }
        }
        if yawn > 0 { p.surprise = max(p.surprise, yawn) }
        p.growth = vitals?.stage.scale ?? 1
        p.stage = vitals?.stage ?? .adult
        p.youth = p.stage.youth
        p.form = vitals?.form
        p.hushAge = t - hushAt
        if onCall {
            // No combo counter on a call.
        } else if combo >= Self.comboShownFrom {
            p.combo = combo
            p.comboAlpha = 1
        } else if t - comboEndedAt < 1.2 && shownCombo >= Self.comboShownFrom {
            p.combo = shownCombo
            p.comboAlpha = CGFloat(1 - (t - comboEndedAt) / 1.2)
        }
        p.comboPop = CGFloat(max(0, 1 - (t - comboBumpAt) / 0.35))
        p.sweat = t < sweatUntil ? CGFloat(min(1, (sweatUntil - t) / 0.6)) : 0
        p.lowBattery = lowBattery ? power?.level : nil
        p.agent = agent
        if let m = meeting {
            let left = m.start.timeIntervalSinceNow
            p.sign = (title: m.title, minutes: left > 0 ? Int(ceil(left / 60)) : 0, link: m.hasLink)
            p.signAge = t - meetingAt
        }
        if let s = speech, t < s.until + 0.3 {
            p.speech = s.text
            p.speechAge = t - s.at
            p.speechAlpha = CGFloat(min(1, min((t - s.at) / 0.15, (s.until + 0.3 - t) / 0.3)))
            p.agent = nil      // one bubble at a time
            p.hush = 0
        } else if speech != nil {
            speech = nil
        }
        return p
    }

    // MARK: - Typing streak

    private func countStreak(at t: TimeInterval, leftHand: Bool) {
        if combo > 0 && t - lastKeyAt > Self.comboGap { finishCombo(at: t) }
        keyTimes.append(t)
        combo += 1
        if combo == Self.comboShownFrom { comboBumpAt = t }
        if combo >= nextMilestone {
            comboBumpAt = t
            label("×\(combo)!", x: 80, y: 34, color: NSColor(hex: "#FFD34D"), size: 15, at: t)
            burst(.confetti, count: 16, x: 30, y: -20, speed: 60...150, life: 1.3, at: t)
            nextMilestone = Self.milestone(after: nextMilestone)
        }
        // Sparks fly from the paw once the keyboard is warm.
        if heat > 0.3 {
            let pawX: CGFloat = leftHand ? 57 : 103
            for _ in 0..<(heat > 0.75 ? 3 : 1) {
                particles.append(Particle(kind: .spark, x: pawX + CGFloat.random(in: -8...8), y: 146,
                                          vx: CGFloat.random(in: -90...90) + (leftHand ? -25 : 25),
                                          vy: CGFloat.random(in: -230 ... -130),
                                          born: t, life: Double.random(in: 0.35...0.6), size: CGFloat.random(in: 0.8...1.2)))
            }
        }
    }

    private static func milestone(after m: Int) -> Int {
        let steps = [50, 100, 200, 300, 500, 750, 1000]
        return steps.first { $0 > m } ?? m + 500
    }

    private func finishCombo(at t: TimeInterval) {
        // A long, fast run ends with a "phew": sweat and a puff of steam.
        if combo >= 120 && peakHeat > 0.6 {
            sweatUntil = t + 2.6
            for i in 0..<4 {
                particles.append(Particle(kind: .steam, x: 64 + CGFloat(i) * 11, y: 52,
                                          vx: CGFloat.random(in: -10...10), vy: -25,
                                          born: t + Double(i) * 0.12, life: 1.3, size: 1))
            }
        }
        if combo >= 100 && combo > bestCombo {
            bestCombo = combo
            onNewRecord?(combo)
            label(String(localized: "Рекорд ×\(combo)!"), x: 80, y: 20, color: NSColor(hex: "#FFC93C"), size: 15, at: t)
            burst(.confetti, count: 28, x: 80, y: 10, speed: 80...200, life: 1.7, at: t)
            cheerUntil = t + 1.4
        }
        shownCombo = combo
        comboEndedAt = t
        combo = 0
        peakHeat = 0
        nextMilestone = 50
    }

    // MARK: - Motion helpers

    private func jump(_ velocity: CGFloat) {
        guard !onCall else { return }
        if hopY < 2 {
            hopV = velocity
            stretch = 0.3
        } else {
            hopV = max(hopV, velocity * 0.6)
        }
    }

    private func updateHop(_ dt: CGFloat) {
        if hopY > 0 || hopV > 0 {
            hopV -= 1000 * dt
            hopY += hopV * dt
            if hopY <= 0 {
                hopY = 0
                if hopV < -60 { stretch = -0.45 }
                hopV = 0
            }
        }
        approach(&stretch, 0, rate: 9, dt)
    }

    private static let noteColors = ["#7C6CF2", "#5DA9FF", "#FF5D82", "#2FBF71"].map(NSColor.init(hex:))

    private func burst(_ kind: Particle.Kind, count: Int, x: CGFloat, y: CGFloat,
                       speed: ClosedRange<CGFloat>, life: TimeInterval, at t: TimeInterval) {
        for _ in 0..<count {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let v = CGFloat.random(in: speed)
            particles.append(Particle(kind: kind, x: x, y: y, vx: cos(a) * v, vy: sin(a) * v - 60,
                                      born: t, life: life * Double.random(in: 0.8...1.1),
                                      color: kind == .star ? NSColor(hex: "#FFD34D") : EffectsRenderer.confettiColors.randomElement()!,
                                      size: CGFloat.random(in: 0.8...1.2), spin: CGFloat.random(in: -8...8)))
        }
    }

    private func label(_ text: String, x: CGFloat, y: CGFloat, color: NSColor, size: CGFloat, at t: TimeInterval) {
        labels.append(FloatLabel(text: text, x: x, y: y, born: t, color: color, size: size))
    }

    private func advanceParticles(_ dt: CGFloat, at t: TimeInterval) {
        for i in particles.indices where t >= particles[i].born {
            particles[i].x += particles[i].vx * dt
            particles[i].y += particles[i].vy * dt
            particles[i].vy += particles[i].gravity * dt
            if particles[i].kind == .confetti { particles[i].vx *= max(0, 1 - 1.8 * dt) }
        }
        particles.removeAll { t - $0.born > $0.life }
        labels.removeAll { t - $0.born > $0.life }
    }

    /// Paw goes down fast and comes back up over ~0.15 s.
    private func hit(_ age: TimeInterval) -> CGFloat {
        if age < 0 || age > 0.15 { return 0 }
        return CGFloat(1 - age / 0.15)
    }

    private func approach(_ value: inout CGFloat, _ target: CGFloat, rate: CGFloat, _ dt: CGFloat) {
        value += (target - value) * min(1, dt * rate)
        if abs(value - target) < 0.002 { value = target }
    }

    private func clamp(_ v: CGFloat) -> CGFloat { min(max(v, -1), 1) }
}
