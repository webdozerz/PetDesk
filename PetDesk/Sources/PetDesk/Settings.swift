import AppKit
import SwiftUI

/// How big the pet stands on the desktop.
enum PetSize: String, CaseIterable, Identifiable {
    case small, medium, large
    var id: String { rawValue }
    var scale: CGFloat { switch self { case .small: 0.75; case .medium: 1; case .large: 1.4 } }
    var title: String { switch self { case .small: String(localized: "Маленький"); case .medium: String(localized: "Средний"); case .large: String(localized: "Большой") } }
}

/// The interface language: the system's, or one of the app's localizations for this app only.
/// macOS picks the language once at launch, so a new choice takes effect after a relaunch.
enum AppLanguage: Hashable, Identifiable {
    case system
    case code(String)
    var id: String { if case .code(let code) = self { code } else { "system" } }

    /// Every language the app is translated into (its `.lproj` folders), by name.
    /// `localizations` can list a language twice (from `CFBundleLocalizations` and from the `.lproj` folder).
    static let available: [AppLanguage] = Array(Set(Bundle.main.localizations.filter { $0 != "Base" }))
        .map { AppLanguage.code($0) }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }

    /// The language's own name ("Русский", "English"); "Как в системе" for the system's.
    var title: String {
        switch self {
        case .system: return String(localized: "Как в системе")
        case .code(let code):
            let locale = Locale(identifier: code)
            return locale.localizedString(forLanguageCode: code)?.capitalized(with: locale) ?? code
        }
    }

    /// The choice saved for this app (`AppleLanguages` in its own defaults, as System Settings stores it).
    static var chosen: AppLanguage {
        let saved = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"]
        guard let first = (saved as? [String])?.first else { return .system }
        return available.first { Locale(identifier: first).language.languageCode?.identifier == $0.id } ?? .system
    }

    static func choose(_ language: AppLanguage) {
        if case .code(let code) = language {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
    }

    /// The localization the running app shows.
    static let running = Bundle.main.preferredLocalizations.first ?? "en"

    /// The localization this choice would show after a relaunch.
    var resolved: String {
        if case .code(let code) = self { return code }
        let system = CFPreferencesCopyValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication,
                                            kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        return Bundle.preferredLocalizations(from: Self.available.map(\.id),
                                             forPreferences: system ?? Locale.preferredLanguages).first ?? "en"
    }

    var needsRelaunch: Bool { resolved != Self.running }

    /// Starts a fresh copy of the app and quits this one.
    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

/// Every on/off setting the menu and the settings window share.
enum Setting: Hashable {
    case streak, macReactions, agents, tasks, calendar, seasons, flow, copy, music
    case callQuiet, hideFromCapture, passwordGuard, life, login, visible
}

enum SettingsAction {
    case copyAgentPrompt, copyHook(String), restartLife, openPetsFolder, grantAccess, clearAgents, donate
}

enum Links {
    /// Donation page (T-Bank fundraiser), opened in the default browser.
    static let donate = URL(string: "https://t.tb.ru/pm_short/5lM1tD5oliB")!
}

/// Read-only lines shown next to the settings: records, today's numbers, access.
struct SettingsStatus {
    var keyboardAccess = true
    var life: [String] = []
    var meters: LifeMeters?
    var bestCombo: String?
    var flow = ""
    var season: String?
    var gift: String?
    var calendar: [String] = []
    var agentsShown = false
}

struct LifeMeters {
    var growth: Double
    var mood: Double
    var energy: Double
}

/// The app side of the settings window: AppDelegate applies every change exactly as the menu does.
protocol SettingsHost: AnyObject {
    var allPets: [Pet] { get }
    var selectedPetId: String { get }
    func choosePet(_ id: String)
    var selectedSize: PetSize { get }
    func chooseSize(_ size: PetSize)
    func isOn(_ setting: Setting) -> Bool
    func set(_ setting: Setting, _ on: Bool)
    func run(_ action: SettingsAction)
    func settingsStatus() -> SettingsStatus
    /// The live pet's age and holiday, so the preview looks like the pet on the desktop.
    var currentVitals: Vitals? { get }
    var currentSeason: Season? { get }
}

final class SettingsModel: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case pet, reactions, integrations, system
        var id: String { rawValue }
        var title: String {
            switch self {
            case .pet: String(localized: "Питомец")
            case .reactions: String(localized: "Реакции")
            case .integrations: String(localized: "Подключения")
            case .system: String(localized: "Система")
            }
        }
    }

    weak var host: SettingsHost?
    let stage = PreviewStageView()

    @Published var tab: Tab = .pet
    @Published private(set) var petId = ""
    @Published private(set) var size: PetSize = .medium
    @Published private(set) var values: [Setting: Bool] = [:]
    @Published private(set) var status = SettingsStatus()
    @Published var language = AppLanguage.chosen { didSet { AppLanguage.choose(language) } }
    @Published var background: PreviewStageView.Background = .light { didSet { stage.background = background } }
    /// nil: the age the pet really has.
    @Published var age: PetLife.Stage? { didSet { syncStage() } }
    /// A pet under the pointer in the list: the preview shows it without choosing it.
    @Published var hoverPetId: String? { didSet { syncStage() } }

    private(set) var thumbnails: [String: NSImage] = [:]

    init(host: SettingsHost) {
        self.host = host
        for pet in host.allPets { thumbnails[pet.id] = Self.thumbnail(pet) }
        refresh()
    }

    var pets: [Pet] { host?.allPets ?? [] }

    func refresh() {
        guard let host else { return }
        petId = host.selectedPetId
        size = host.selectedSize
        var v: [Setting: Bool] = [:]
        for s in [Setting.streak, .macReactions, .agents, .tasks, .calendar, .seasons, .flow, .copy, .music,
                  .callQuiet, .hideFromCapture, .passwordGuard, .life, .login, .visible] {
            v[s] = host.isOn(s)
        }
        values = v
        status = host.settingsStatus()
        syncStage()
    }

    func binding(_ setting: Setting) -> Binding<Bool> {
        Binding(get: { self.values[setting] ?? false },
                set: { on in
                    self.values[setting] = on
                    self.host?.set(setting, on)
                    // Some changes finish later (calendar access, login item): read back what stuck.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.refresh() }
                })
    }

    func choosePet(_ id: String) {
        host?.choosePet(id)
        refresh()
        stage.play(.hello)
    }

    func chooseSize(_ size: PetSize) {
        host?.chooseSize(size)
        refresh()
    }

    func run(_ action: SettingsAction) {
        host?.run(action)
        refresh()
    }

    func play(_ demo: PreviewDemo) { stage.play(demo) }

    /// Shows a growth stage in the preview: the age picker follows, so it stays after the demo.
    func grow(to stage: PetLife.Stage) {
        age = stage
        self.stage.play(.age(stage))
    }

    private func syncStage() {
        guard let host else { return }
        let id = hoverPetId ?? petId
        if let pet = host.allPets.first(where: { $0.id == id }) { stage.pet = pet }
        stage.sizeScale = size.scale
        var vitals = host.currentVitals ?? Vitals()
        if let age {
            vitals.stage = age
            vitals.form = nil
        }
        stage.vitals = vitals
        stage.season = host.currentSeason
    }

    /// A still picture of the pet for the list.
    private static func thumbnail(_ pet: Pet) -> NSImage {
        let pose = PetBrain().pose(pointer: CGPoint(x: 0, y: -40), systemIdle: 0)
        let size = PetRenderer.canvas
        return NSImage(size: size, flipped: true) { _ in
            PetRenderer.draw(pet, pose: pose)
            return true
        }
    }
}
