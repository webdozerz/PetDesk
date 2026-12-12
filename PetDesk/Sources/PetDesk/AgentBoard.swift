import Foundation

/// What AI coding agents (Claude Code, Codex, any script) told the pet about their work.
///
/// Agents report through the URL scheme, which needs no network access:
/// `open -g "petdesk://agent?state=working&source=claude&id=<session>"`.
/// States: `working`, `waiting` (needs you), `done`, `end` (forget this session).
final class AgentBoard {
    enum State: Int, Comparable {
        case done, working, waiting
        static func < (a: State, b: State) -> Bool { a.rawValue < b.rawValue }

        init?(word: String) {
            switch word.lowercased() {
            case "working", "thinking", "busy", "start", "running": self = .working
            case "waiting", "input", "permission", "attention", "ask": self = .waiting
            case "done", "stop", "finished", "complete", "ready": self = .done
            default: return nil
            }
        }
    }

    struct Entry {
        var state: State
        var source: String
        var since: TimeInterval
    }

    /// How long each state stays without news before it is dropped (a crashed agent never says "end").
    static func lifetime(of state: State) -> TimeInterval {
        switch state {
        case .done: 12
        case .working: 30 * 60
        case .waiting: 2 * 60 * 60
        }
    }

    private(set) var entries: [String: Entry] = [:]

    /// A parsed `petdesk://agent?...` request: `state == nil` means "forget this session".
    struct Update { var id: String; var source: String; var state: State? }

    static func parse(_ url: URL) -> Update? {
        guard url.scheme?.lowercased() == "petdesk",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // Accept both petdesk://agent?state=done and petdesk://agent/done.
        guard (parts.host ?? "").lowercased() == "agent" else { return nil }
        var query: [String: String] = [:]
        for item in parts.queryItems ?? [] { query[item.name.lowercased()] = item.value ?? "" }
        let word = query["state"] ?? url.pathComponents.dropFirst().first ?? ""
        let source = (query["source"]?.isEmpty == false ? query["source"]! : "agent")
        let id = (query["id"]?.isEmpty == false ? query["id"]! : source)
        switch word.lowercased() {
        case "end", "clear", "reset", "idle", "exit":
            return Update(id: id, source: source, state: nil)
        default:
            guard let state = State(word: word) else { return nil }
            return Update(id: id, source: source, state: state)
        }
    }

    /// Returns the previous state of this session.
    @discardableResult
    func apply(_ update: Update, now: TimeInterval) -> State? {
        let old = entries[update.id]?.state
        if let state = update.state {
            let since = old == state ? entries[update.id]!.since : now
            entries[update.id] = Entry(state: state, source: update.source, since: since)
        } else {
            entries[update.id] = nil
        }
        return old
    }

    func clear() { entries.removeAll() }

    func prune(now: TimeInterval) {
        entries = entries.filter { now - $0.value.since < Self.lifetime(of: $0.value.state) }
    }

    /// Typing after a "done" means the person has seen it.
    func acknowledgeDone(now: TimeInterval) {
        entries = entries.filter { $0.value.state != .done || now - $0.value.since < 2 }
    }

    /// The most urgent state across sessions: waiting > working > done.
    func summary(now: TimeInterval) -> AgentBadge? {
        guard let top = entries.values.map(\.state).max() else { return nil }
        let same = entries.values.filter { $0.state == top }
        let since = same.map(\.since).max() ?? now
        let age = now - since
        var alpha: CGFloat = 1
        if top == .done {
            let left = Self.lifetime(of: .done) - age
            alpha = CGFloat(min(1, max(0, left / 1.5)))
        }
        return AgentBadge(state: top, count: same.count, age: age, alpha: alpha)
    }
}
