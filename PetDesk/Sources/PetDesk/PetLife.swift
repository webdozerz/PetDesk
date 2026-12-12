import Foundation

/// How a pet lives along with you: it grows from your typing, gets tired when you work without breaks
/// or late at night, and is happier when you take breaks and pet it. Kept per pet, only on this Mac.
struct PetLife: Codable, Equatable {
    enum Stage: Int, Codable, Comparable, CaseIterable {
        case baby, teen, adult
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }

        /// Lifetime growth points needed to reach this stage (see `points`).
        var threshold: Int {
            switch self { case .baby: 0; case .teen: 15_000; case .adult: 150_000 }
        }
        var next: Stage? { Stage(rawValue: rawValue + 1) }
        /// 1 baby, 0.5 teen, 0 adult: how childlike the proportions are.
        var youth: CGFloat {
            switch self { case .baby: 1; case .teen: 0.5; case .adult: 0 }
        }
        /// Name in `pet.json` (`"stages": {"baby": …}`) and in sprite subfolders.
        var key: String {
            switch self { case .baby: "baby"; case .teen: "teen"; case .adult: "adult" }
        }
        /// The whole pet is drawn at this size.
        var scale: CGFloat {
            switch self { case .baby: 0.72; case .teen: 0.86; case .adult: 1 }
        }
        var title: String {
            switch self { case .baby: String(localized: "Малыш"); case .teen: String(localized: "Подросток"); case .adult: String(localized: "Взрослый") }
        }
    }

    /// A rare look decided once, when the pet grows up.
    enum Form: String, Codable {
        /// Grew up mostly happy: a soft golden glow and sparkles.
        case shining
        /// Grew up typing at night: little stars around it.
        case night

        var title: String {
            switch self { case .shining: String(localized: "сияющий"); case .night: String(localized: "ночной") }
        }
    }

    enum Event {
        case petted, breakTaken, taskOk, taskFailed, agentDone, rageClicks
    }

    // Tuning, in one place.
    static let breakAfter: TimeInterval = 5 * 60        // idle this long counts as a break
    static let activeWindow: TimeInterval = 60          // input within this counts as working
    static let drainTime: TimeInterval = 4 * 60 * 60    // nonstop daytime work empties energy
    static let longStreak: TimeInterval = 50 * 60       // past this without a break, energy drains twice as fast
    static let refillTime: TimeInterval = 20 * 60       // a break this long refills energy
    static let moodRest = 0.6                           // mood drifts back here
    static let moodDriftTime: TimeInterval = 3 * 60 * 60
    static let nightHours = 0..<5
    static let tapPoints = 10                           // a tap on the pet is worth this many key presses
    static let tapsPerDay = 100                         // taps past this in a day do not count, so clicking cannot replace work

    var keystrokes = 0
    var nightKeystrokes = 0
    /// Taps on the pet that counted towards growth.
    var taps = 0
    var tapDay = ""
    var tapsToday = 0
    var mood = 0.7
    var energy = 1.0
    /// Seconds of work since the last break.
    var workStreak: TimeInterval = 0
    /// Mood integrated over awake time, for the rare form.
    var moodTime: Double = 0
    var awakeTime: Double = 0
    var form: Form?
    var lastUpdate = Date()

    /// What the pet grows from: every key press, and every counted tap on the pet.
    var points: Int { keystrokes + taps * Self.tapPoints }

    var stage: Stage {
        Stage.allCases.last { points >= $0.threshold } ?? .baby
    }

    /// 0…1 towards the next stage; 1 when grown up.
    var growth: Double {
        guard let next = stage.next else { return 1 }
        let from = Double(stage.threshold), to = Double(next.threshold)
        return min(max((Double(points) - from) / (to - from), 0), 1)
    }

    var averageMood: Double { awakeTime > 0 ? moodTime / awakeTime : mood }

    /// Returns the new stage when this key press made the pet grow.
    mutating func keyPressed(at date: Date, calendar: Calendar = .current) -> Stage? {
        let before = stage
        keystrokes += 1
        if Self.nightHours.contains(calendar.component(.hour, from: date)) { nightKeystrokes += 1 }
        return grew(from: before)
    }

    /// A tap on the pet. Returns the new stage when it made the pet grow; past the daily limit it does not count.
    mutating func tapped(at date: Date, calendar: Calendar = .current) -> Stage? {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        let day = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        if tapDay != day { tapDay = day; tapsToday = 0 }
        guard tapsToday < Self.tapsPerDay else { return nil }
        let before = stage
        tapsToday += 1
        taps += 1
        return grew(from: before)
    }

    private mutating func grew(from before: Stage) -> Stage? {
        let after = stage
        guard after > before else { return nil }
        if after == .adult && form == nil { form = Self.rareForm(for: self) }
        return after
    }

    static func rareForm(for life: PetLife) -> Form? {
        if life.averageMood >= 0.75 { return .shining }
        if life.keystrokes > 0 && Double(life.nightKeystrokes) / Double(life.keystrokes) >= 0.25 { return .night }
        return nil
    }

    mutating func apply(_ event: Event) {
        let delta: Double
        switch event {
        case .petted: delta = 0.04
        case .breakTaken: delta = 0.1
        case .taskOk: delta = 0.05
        case .agentDone: delta = 0.03
        case .taskFailed: delta = -0.03
        case .rageClicks: delta = -0.08
        }
        mood = min(max(mood + delta, 0), 1)
    }

    /// Moves the clock to `date`. `idle` is how long there has been no input at all.
    /// Returns true when a break just ended (the user is back after resting).
    @discardableResult
    mutating func advance(to date: Date, idle: TimeInterval, calendar: Calendar = .current) -> Bool {
        let dt = date.timeIntervalSince(lastUpdate)
        lastUpdate = date
        guard dt > 0 else { return false }

        // The app was not running or the Mac slept: that time was a rest.
        if dt > Self.breakAfter {
            rest(dt)
            workStreak = 0
            return false
        }

        var breakEnded = false
        if idle >= Self.breakAfter {
            rest(dt)
            workStreak = 0
        } else if idle < Self.activeWindow {
            // Coming back after a real break deserves a thank-you.
            if wasResting { breakEnded = true }
            let night = Self.nightHours.contains(calendar.component(.hour, from: date))
            var rate = 1 / Self.drainTime
            if workStreak > Self.longStreak { rate *= 2 }
            if night { rate *= 2 }
            energy = max(0, energy - dt * rate)
            workStreak += dt
            if night { mood = max(0, mood - dt / (6 * 60 * 60)) }
        }
        wasResting = idle >= Self.breakAfter

        // Mood drifts home; an exhausted pet is grumpier.
        let home = energy < 0.25 ? Self.moodRest - 0.25 : Self.moodRest
        mood += (home - mood) * min(1, dt / Self.moodDriftTime)
        moodTime += mood * dt
        awakeTime += dt
        return breakEnded
    }

    private mutating func rest(_ dt: TimeInterval) {
        energy = min(1, energy + dt / Self.refillTime)
    }

    /// Not saved: whether the last update was during a break.
    private var wasResting = false

    private enum CodingKeys: String, CodingKey {
        case keystrokes, nightKeystrokes, taps, tapDay, tapsToday, mood, energy, workStreak, moodTime, awakeTime, form, lastUpdate
    }

    init() {}

    /// Lives saved before taps counted have no tap fields: they start from zero.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        keystrokes = try c.decode(Int.self, forKey: .keystrokes)
        nightKeystrokes = try c.decode(Int.self, forKey: .nightKeystrokes)
        taps = try c.decodeIfPresent(Int.self, forKey: .taps) ?? 0
        tapDay = try c.decodeIfPresent(String.self, forKey: .tapDay) ?? ""
        tapsToday = try c.decodeIfPresent(Int.self, forKey: .tapsToday) ?? 0
        mood = try c.decode(Double.self, forKey: .mood)
        energy = try c.decode(Double.self, forKey: .energy)
        workStreak = try c.decode(TimeInterval.self, forKey: .workStreak)
        moodTime = try c.decode(Double.self, forKey: .moodTime)
        awakeTime = try c.decode(Double.self, forKey: .awakeTime)
        form = try c.decodeIfPresent(Form.self, forKey: .form)
        lastUpdate = try c.decode(Date.self, forKey: .lastUpdate)
    }
}

/// Keeps the current pet's `PetLife` in UserDefaults and ticks it along.
final class LifeKeeper {
    private(set) var life = PetLife()
    private(set) var petId = ""
    var enabled = true
    var onGrow: ((PetLife.Stage) -> Void)?
    var onBreakEnded: (() -> Void)?

    private let defaults: UserDefaults
    private var dirty = false

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ id: String) -> String { "life.\(id)" }

    func load(petId id: String) {
        save()
        petId = id
        if let data = defaults.data(forKey: key(id)), let saved = try? JSONDecoder().decode(PetLife.self, from: data) {
            life = saved
        } else {
            life = PetLife()
        }
        life.advance(to: Date(), idle: 0)
        dirty = true
    }

    func save() {
        guard dirty, !petId.isEmpty, let data = try? JSONEncoder().encode(life) else { return }
        defaults.set(data, forKey: key(petId))
        dirty = false
    }

    func keyPressed() {
        if let stage = life.keyPressed(at: Date()), enabled { onGrow?(stage) }
        dirty = true
    }

    func tapped() {
        if let stage = life.tapped(at: Date()), enabled { onGrow?(stage) }
        dirty = true
    }

    func apply(_ event: PetLife.Event) {
        life.apply(event)
        dirty = true
    }

    func tick(idle: TimeInterval) {
        if life.advance(to: Date(), idle: idle), enabled {
            life.apply(.breakTaken)
            onBreakEnded?()
        }
        dirty = true
    }

    func reset() {
        life = PetLife()
        dirty = true
        save()
    }
}
