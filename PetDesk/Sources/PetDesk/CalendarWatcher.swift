import EventKit
import Foundation

/// The next meeting from the user's calendars, a few minutes before it starts.
/// Reads events only on this Mac (EventKit, with the user's permission) and keeps nothing.
final class CalendarWatcher {
    struct Meeting: Equatable {
        var id: String
        var title: String
        var start: Date
        var link: URL?
    }

    /// Remind this long before the start.
    static let lead: TimeInterval = 5 * 60
    /// Keep the sign up this long after the start, in case you are running late.
    static let grace: TimeInterval = 2 * 60

    var onChange: ((Meeting?) -> Void)?
    private(set) var current: Meeting?
    private let store = EKEventStore()
    private var timer: Timer?
    private var changeToken: NSObjectProtocol?
    private var dismissed: Set<String> = []

    static var hasAccess: Bool {
        if #available(macOS 14.0, *) { return EKEventStore.authorizationStatus(for: .event) == .fullAccess }
        return EKEventStore.authorizationStatus(for: .event) == .authorized
    }

    static var wasDenied: Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        return status == .denied || status == .restricted
    }

    /// For the menu: what macOS says about calendar access.
    static var accessDescription: String {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: String(localized: "доступ ещё не запрашивался")
        case .denied: String(localized: "доступ запрещён")
        case .restricted: String(localized: "доступ ограничен системой")
        case .writeOnly: String(localized: "доступ только на запись")
        case .fullAccess: String(localized: "доступ есть")
        @unknown default: String(localized: "доступ неизвестен")
        }
    }

    /// For the menu: how many calendars and events today the app can see.
    func visibility(now: Date = Date()) -> (calendars: Int, events: Int) {
        let cals = store.calendars(for: .event)
        let start = Calendar.current.startOfDay(for: now)
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: start.addingTimeInterval(2 * 86400), calendars: nil))
        return (cals.count, events.count)
    }

    /// For the menu: the next timed meeting today or tomorrow, whether or not it is close yet.
    func nextMeeting(now: Date = Date()) -> (title: String, start: Date)? {
        guard Self.hasAccess else { return nil }
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(24 * 60 * 60), calendars: nil)
        return store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.startDate > now }
            .sorted { $0.startDate < $1.startDate }
            .first
            .map { ($0.title ?? "", $0.startDate) }
    }

    /// Asks for calendar access if it was never asked; calls back on the main queue.
    func requestAccess(_ done: @escaping (Bool) -> Void) {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                // A store created before access was granted stays empty until it is reset.
                self?.store.reset()
                done(granted)
            }
        }
    }

    func start() {
        guard timer == nil, Self.hasAccess else { return }
        store.refreshSourcesIfNecessary()
        let timer = Timer(timeInterval: 20, repeats: true) { [weak self] _ in self?.check() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        changeToken = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.check()
        }
        check()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let changeToken { NotificationCenter.default.removeObserver(changeToken) }
        changeToken = nil
        update(nil)
    }

    /// Hides the sign for this meeting (it was clicked, or you joined the call).
    func dismissCurrent() {
        guard let current else { return }
        dismissed.insert(current.id)
        update(nil)
    }

    func check(now: Date = Date()) {
        guard Self.hasAccess else { update(nil); return }
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-Self.grace),
                                                 end: now.addingTimeInterval(Self.lead), calendars: nil)
        let next = store.events(matching: predicate)
            .filter { event in
                !event.isAllDay && event.status != .canceled && !Self.declined(event)
                    && event.startDate > now.addingTimeInterval(-Self.grace) && event.startDate <= now.addingTimeInterval(Self.lead)
            }
            .sorted { $0.startDate < $1.startDate }
            .first
            .map { event in
                Meeting(id: "\(event.calendarItemIdentifier)@\(event.startDate.timeIntervalSince1970)",
                        title: event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                        start: event.startDate,
                        link: Self.meetingLink(url: event.url, location: event.location, notes: event.notes))
            }
        update(next.flatMap { dismissed.contains($0.id) ? nil : $0 })
    }

    private func update(_ meeting: Meeting?) {
        guard meeting != current else { return }
        current = meeting
        onChange?(meeting)
    }

    private static func declined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    // MARK: - Meeting link

    private static let knownHosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com",
                                     "telemost.yandex.ru", "telemost.360.yandex.ru", "webex.com", "whereby.com",
                                     "meet.jit.si", "facetime.apple.com", "ktalk.ru", "salutejazz.ru", "jazz.sber.ru"]

    /// A video call link from the event: its URL field, else a known call link in the location or notes,
    /// else any web link in the location.
    static func meetingLink(url: URL?, location: String?, notes: String?) -> URL? {
        if let url, url.scheme?.hasPrefix("http") == true { return url }
        let found = [location, notes].compactMap { $0 }.flatMap { links(in: $0) }
        return found.first(where: isCallLink) ?? links(in: location ?? "").first
    }

    static func isCallLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return knownHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    private static func links(in text: String) -> [URL] {
        guard let detector else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap(\.url)
            .filter { $0.scheme?.hasPrefix("http") == true }
    }
}
