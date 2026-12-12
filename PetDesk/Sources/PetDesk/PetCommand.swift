import Foundation

/// Things anyone can ask the pet to do: from Shortcuts, scripts, the terminal.
///   petdesk://say?text=Привет            — a speech bubble for a few seconds
///   petdesk://call                       — the pet shows up and comes to the screen with the pointer
///   petdesk://react?kind=joy             — joy | sad | surprise | love | sleep | dance
enum PetCommand: Equatable {
    case say(String)
    case call
    case react(Reaction)

    enum Reaction: String, CaseIterable {
        case joy, sad, surprise, love, sleep, dance

        var title: String {
            switch self {
            case .joy: String(localized: "Радость")
            case .sad: String(localized: "Грусть")
            case .surprise: String(localized: "Удивление")
            case .love: String(localized: "Любовь")
            case .sleep: String(localized: "Сон")
            case .dance: String(localized: "Танец")
            }
        }

        init?(word: String) {
            switch word.lowercased() {
            case "joy", "happy", "cheer", "радость": self = .joy
            case "sad", "грусть": self = .sad
            case "surprise", "wow", "удивление": self = .surprise
            case "love", "heart", "hearts", "любовь": self = .love
            case "sleep", "nap", "сон": self = .sleep
            case "dance", "танец": self = .dance
            default: return nil
            }
        }
    }

    static let maxText = 80

    static func parse(_ url: URL) -> PetCommand? {
        guard url.scheme?.lowercased() == "petdesk",
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        var query: [String: String] = [:]
        for item in parts.queryItems ?? [] { query[item.name.lowercased()] = item.value ?? "" }
        let path = url.pathComponents.dropFirst().first
        switch (parts.host ?? "").lowercased() {
        case "say":
            let text = (query["text"] ?? path ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : .say(String(text.prefix(maxText)))
        case "call", "come", "show":
            return .call
        case "react":
            return Reaction(word: query["kind"] ?? path ?? "").map { .react($0) }
        default:
            return nil
        }
    }
}
