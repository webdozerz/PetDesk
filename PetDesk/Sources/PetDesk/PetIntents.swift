import AppIntents
import AppKit

// Actions for Shortcuts.app, Spotlight and Siri. Each one does the same as a petdesk:// link.

@MainActor
private func perform(_ command: PetCommand) {
    (NSApp.delegate as? AppDelegate)?.perform(command)
}

struct SayIntent: AppIntent {
    static let title: LocalizedStringResource = "Сказать питомцу"
    static let description = IntentDescription("Питомец показывает фразу в облачке над головой.")

    @Parameter(title: "Фраза")
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Сказать питомцу \(\.$text)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { PetDesk.perform(.say(String(text.prefix(PetCommand.maxText)))) }
        return .result()
    }
}

struct CallPetIntent: AppIntent {
    static let title: LocalizedStringResource = "Позвать питомца"
    static let description = IntentDescription("Питомец появляется, если был спрятан, и прибегает на экран с курсором.")

    @MainActor
    func perform() async throws -> some IntentResult {
        PetDesk.perform(.call)
        return .result()
    }
}

enum PetReaction: String, AppEnum {
    case joy, sad, surprise, love, sleep, dance

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Реакция"
    static let caseDisplayRepresentations: [PetReaction: DisplayRepresentation] = [
        .joy: "Радость",
        .sad: "Грусть",
        .surprise: "Удивление",
        .love: "Любовь",
        .sleep: "Сон",
        .dance: "Танец",
    ]
}

struct ReactIntent: AppIntent {
    static let title: LocalizedStringResource = "Показать реакцию питомца"
    static let description = IntentDescription("Питомец радуется, грустит, удивляется, сыплет сердечками, засыпает или танцует.")

    @Parameter(title: "Реакция", default: .joy)
    var reaction: PetReaction

    static var parameterSummary: some ParameterSummary {
        Summary("Показать \(\.$reaction)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let r = PetCommand.Reaction(rawValue: reaction.rawValue) { PetDesk.perform(.react(r)) }
        return .result()
    }
}

struct PetShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CallPetIntent(), phrases: ["Позвать питомца в \(.applicationName)"],
                    shortTitle: "Позвать питомца", systemImageName: "pawprint.fill")
        AppShortcut(intent: ReactIntent(), phrases: ["Порадовать питомца в \(.applicationName)"],
                    shortTitle: "Реакция питомца", systemImageName: "sparkles")
        AppShortcut(intent: SayIntent(), phrases: ["Сказать питомцу в \(.applicationName)"],
                    shortTitle: "Сказать питомцу", systemImageName: "text.bubble")
    }
}
