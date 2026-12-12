import AppKit
import Sparkle

/// Updates through Sparkle. The feed is appcast.xml of the latest GitHub release; every update is checked
/// against the EdDSA key in Info.plist (SUPublicEDKey) before it is installed. The app itself has no network
/// entitlement: Sparkle's own XPC services download the feed and the update and replace the app.
final class Updater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private enum Key { static let expected = "updateExpected" }

    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self,
                                                               userDriverDelegate: self)
    /// False when the build has no feed or key (a local build) or Sparkle could not start: no menu item then.
    private(set) var isAvailable = false
    /// A scheduled check found an update while PetDesk was in the background: the menu shows it.
    private(set) var hasPendingUpdate = false

    var canCheck: Bool { isAvailable && controller.updater.canCheckForUpdates }

    func start() {
        let info = Bundle.main.infoDictionary ?? [:]
        let key = info["SUPublicEDKey"] as? String ?? "", feed = info["SUFeedURL"] as? String ?? ""
        guard !key.isEmpty, !feed.isEmpty else { return }
        do {
            try controller.updater.start()
            isAvailable = true
        } catch {
            NSLog("PetDesk: updater did not start: \(error.localizedDescription)")
        }
        reportPreviousInstall()
    }

    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // MARK: - Outcome of the last install

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        UserDefaults.standard.set(item.displayVersionString, forKey: Key.expected)
    }

    /// The installer runs after PetDesk quits; if the old version starts again, say so once.
    private func reportPreviousInstall() {
        let defaults = UserDefaults.standard
        guard let expected = defaults.string(forKey: Key.expected) else { return }
        defaults.removeObject(forKey: Key.expected)
        let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard expected != current else { return }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Обновление не установилось")
        alert.informativeText = String(localized: "Ожидалась версия \(expected), запущена \(current). Проверьте обновления ещё раз или скачайте новую версию со страницы релизов.")
        alert.addButton(withTitle: String(localized: "Проверить ещё раз"))
        alert.addButton(withTitle: String(localized: "Позже"))
        if alert.runModal() == .alertFirstButtonReturn { checkForUpdates() }
    }

    // MARK: - Gentle reminders (PetDesk lives in the menu bar, without a Dock icon)

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { hasPendingUpdate = true }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { hasPendingUpdate = false }

    func standardUserDriverWillFinishUpdateSession() { hasPendingUpdate = false }
}
