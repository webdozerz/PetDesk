import Foundation

/// Flow: long, steady typing without breaks. Entered after `warmup` minutes in which every minute
/// had at least `minKeysPerMinute` key presses; left after `pauseLimit` seconds without keys
/// or a slow minute. Minutes in flow are summed per day, only on this Mac.
struct FlowTracker: Equatable {
    static let warmup = 10
    static let minKeysPerMinute = 15
    static let slowMinute = 6
    static let pauseLimit: TimeInterval = 90

    enum Change: Equatable {
        case entered
        /// Left flow after this many seconds in it (counting the warm-up).
        case left(TimeInterval)
    }

    /// Key presses per minute, keyed by minutes since 1970; only the last few are kept.
    private var minutes: [Int: Int] = [:]
    private var lastKey: Date?
    private(set) var flowSince: Date?
    private var countedUntil: Date?

    // Saved
    var day = ""
    var todaySeconds: TimeInterval = 0
    var bestSeconds: TimeInterval = 0

    var inFlow: Bool { flowSince != nil }

    private static func minute(_ date: Date) -> Int { Int(date.timeIntervalSince1970 / 60) }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    mutating func keyPressed(at date: Date, calendar: Calendar = .current) -> Change? {
        lastKey = date
        let m = Self.minute(date)
        minutes[m, default: 0] += 1
        minutes = minutes.filter { m - $0.key <= Self.warmup + 1 }
        return update(at: date, calendar: calendar)
    }

    /// Call every few seconds: counts flow time and notices pauses.
    mutating func tick(at date: Date, calendar: Calendar = .current) -> Change? {
        update(at: date, calendar: calendar)
    }

    private mutating func update(at date: Date, calendar: Calendar) -> Change? {
        rollDay(date, calendar: calendar)
        let current = Self.minute(date)
        if let since = flowSince {
            let paused = lastKey.map { date.timeIntervalSince($0) > Self.pauseLimit } ?? true
            let slow = (minutes[current - 1] ?? 0) < Self.slowMinute && date.timeIntervalSince(since) > 60
                && Self.minute(since) < current - 1
            // Flow ends at the last key press: the pause itself is not flow.
            let end = paused || slow ? min(date, lastKey ?? date) : date
            count(until: end, calendar: calendar)
            if paused || slow {
                flowSince = nil
                countedUntil = nil
                return .left(end.timeIntervalSince(since))
            }
            return nil
        }
        // The last `warmup` full minutes were all busy, and you are still typing.
        let steady = (1...Self.warmup).allSatisfy { (minutes[current - $0] ?? 0) >= Self.minKeysPerMinute }
        let typingNow = lastKey.map { date.timeIntervalSince($0) < 30 } ?? false
        guard steady && typingNow else { return nil }
        let start = Date(timeIntervalSince1970: TimeInterval((current - Self.warmup) * 60))
        flowSince = start
        // The warm-up already was flow: count it right away.
        countedUntil = max(start, calendar.startOfDay(for: date))
        count(until: date, calendar: calendar)
        return .entered
    }

    private mutating func count(until date: Date, calendar: Calendar) {
        guard let from = countedUntil, date > from else { return }
        todaySeconds += date.timeIntervalSince(from)
        bestSeconds = max(bestSeconds, todaySeconds)
        countedUntil = date
    }

    private mutating func rollDay(_ date: Date, calendar: Calendar) {
        let key = Self.dayKey(date, calendar: calendar)
        guard key != day else { return }
        day = key
        todaySeconds = 0
        if flowSince != nil { countedUntil = calendar.startOfDay(for: date) }
    }

    static func == (a: FlowTracker, b: FlowTracker) -> Bool {
        a.day == b.day && a.todaySeconds == b.todaySeconds && a.flowSince == b.flowSince
    }
}
