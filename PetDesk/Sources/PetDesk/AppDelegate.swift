import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private enum Key {
        static let pet = "petId", size = "size", guardOn = "passwordGuard"
        static let originX = "originX", originY = "originY", onboarded = "onboarded", hidden = "hidden"
        static let streak = "streak", macReactions = "macReactions", agents = "agents", bestCombo = "bestCombo"
        static let layout = "layoutVersion"
        static let callQuiet = "callQuiet", hideFromCapture = "hideFromCapture"
        static let tasks = "terminalTasks", life = "petLife", calendar = "calendarReminders"
        static let music = "danceToMusic", flowOn = "flowAura", copy = "copyReaction"
        static let flowDay = "flowDay", flowToday = "flowToday", flowBest = "flowBest"
        static let seasons = "seasons", firstSeen = "firstSeen", greetedDay = "greetedDay", giftOpenedDay = "giftOpenedDay"
        static let quitByUser = "quitByUser"
        /// The key press listener has worked at least once: losing it later means macOS dropped the permission.
        static let inputGranted = "inputGranted"
        /// Set from 1.1.2 on: without it the app was updated from an older version, which did not keep `inputGranted`.
        static let launchedVersion = "launchedVersion"
    }
    private typealias Size = PetSize

    private let defaults = UserDefaults.standard
    private var pets: [Pet] = []
    private let brain = PetBrain()
    private let input = InputMonitor()
    private let password = PasswordWatcher()
    private let mac = MacWatcher()
    private let calls = CallWatcher()
    private let life = LifeKeeper()
    private let shelf = FileShelf()
    private let calendar = CalendarWatcher()
    private let sound = SoundWatcher()
    private let clipboard = ClipboardWatcher()
    private let updater = Updater()
    private var flowTracker = FlowTracker()
    private var lifeTimer: Timer?
    private var window: PetWindow!
    private var view: PetView!
    private var statusItem: NSStatusItem!
    private var retryTimer: Timer?
    private lazy var settings = SettingsWindowController(host: self)
    /// True once the pet is set up. Until then links are held back (see applicationDidFinishLaunching).
    private var started = false
    private var finishedLaunching = false
    private var launchURLs: [URL] = []
    private var launchFallback: Timer?

    private var guardEnabled: Bool { defaults.object(forKey: Key.guardOn) as? Bool ?? true }
    private func flag(_ key: String) -> Bool { defaults.object(forKey: key) as? Bool ?? true }
    private var size: Size { Size(rawValue: defaults.string(forKey: Key.size) ?? "") ?? .medium }
    private var currentPet: Pet {
        pets.first { $0.id == defaults.string(forKey: Key.pet) } ?? pets[0]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Agent and terminal hooks report with `open -g petdesk://…`, and `open` launches the app when it is
        // not running. After the user quit PetDesk such a launch must not bring the pet back: the app waits
        // for the link and quits again if it is only a status report (application(_:open:)). The timer is a
        // safety net for a non-default launch that brings no link at all.
        // Links that launched the app arrive before this call and wait in launchURLs.
        finishedLaunching = true
        let urls = launchURLs
        launchURLs = []
        let isDefault = notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true
        if !isDefault, defaults.bool(forKey: Key.quitByUser) {
            if urls.isEmpty {
                launchFallback = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in self?.startUp() }
            } else {
                application(NSApp, open: urls)
            }
            return
        }
        startUp()
        if !urls.isEmpty { application(NSApp, open: urls) }
    }

    private func startUp() {
        guard !started else { return }
        started = true
        launchFallback?.invalidate()
        launchFallback = nil
        defaults.removeObject(forKey: Key.quitByUser)

        PetLibrary.writeExampleIfNeeded()
        pets = PetLibrary.loadAll()

        view = PetView(pet: currentPet, brain: brain)
        window = PetWindow(contentSize: PetRenderer.stage)
        window.contentView = view
        window.delegate = self
        applyCaptureVisibility()
        applySize()
        restorePosition()
        if !defaults.bool(forKey: Key.hidden) { window.orderFrontRegardless() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "PetDesk")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        let context = NSMenu()
        context.delegate = self
        view.contextMenu = context

        view.shelf = shelf
        shelf.onChange = { [weak self] in self?.syncShelf() }
        shelf.prune()
        syncShelf()

        input.onKey = { [weak self] left in
            self?.brain.keyPressed(leftHand: left)
            self?.life.keyPressed()
            self?.flowKey()
        }
        input.onClick = { [weak self] in self?.brain.mouseClicked() }
        password.onChange = { [weak self] active in
            guard let self else { return }
            self.brain.passwordGuard = active && self.guardEnabled
        }
        password.start()

        brain.streakEnabled = flag(Key.streak)
        brain.macReactions = flag(Key.macReactions)
        brain.agentsEnabled = flag(Key.agents)
        brain.tasksEnabled = flag(Key.tasks)
        brain.bestCombo = defaults.integer(forKey: Key.bestCombo)
        brain.onNewRecord = { [weak self] best in self?.defaults.set(best, forKey: Key.bestCombo) }

        mac.onSleep = { [weak self] in self?.brain.dozeOff() }
        mac.onWake = { [weak self] in self?.brain.wakeUp() }
        mac.onPower = { [weak self] power in self?.brain.powerChanged(power) }
        mac.onHot = { [weak self] hot in self?.brain.hot = hot }
        mac.start()

        startLife()

        calls.onChange = { [weak self] status in
            self?.brain.onCall = status.active
            // You joined the call: the reminder has done its job.
            if status.active { self?.calendar.dismissCurrent() }
        }

        sound.onChange = { [weak self] playing in self?.brain.musicPlaying = playing }
        if flag(Key.music) { sound.start() }
        clipboard.onCopy = { [weak self] in self?.brain.copied() }
        if flag(Key.copy) { clipboard.start() }

        calendar.onChange = { [weak self] meeting in
            self?.brain.meeting = meeting.map { ($0.title, $0.start, $0.link != nil) }
        }
        view.onSignClick = { [weak self] in self?.signClicked() }
        view.onGiftClick = { [weak self] in self?.openGift() }
        if defaults.object(forKey: Key.firstSeen) == nil { defaults.set(Date(), forKey: Key.firstSeen) }
        // Off by default: it needs calendar access, asked only when the user turns it on.
        if defaults.bool(forKey: Key.calendar) { calendar.start() }
        if flag(Key.callQuiet) { calls.start() }

        if defaults.bool(forKey: Key.onboarded) {
            let updatedFromOld = defaults.string(forKey: Key.launchedVersion) == nil
            let lost = !input.start() && (defaults.bool(forKey: Key.inputGranted) || updatedFromOld)
            startInput()
            if lost { DispatchQueue.main.async { self.showInputAccessLost() } }
        } else {
            DispatchQueue.main.async { self.showOnboarding() }
        }
        defaults.set(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
                     forKey: Key.launchedVersion)
        // After launch: it may show an alert about an update that did not install.
        DispatchQueue.main.async { self.updater.start() }
    }

    // MARK: - AI agents (petdesk://agent?state=…)

    func application(_ application: NSApplication, open urls: [URL]) {
        guard finishedLaunching else {
            launchURLs += urls
            return
        }
        if !started {
            if urls.allSatisfy(Self.isStatusReport) {
                NSApp.terminate(nil)
                return
            }
            startUp()
        }
        for url in urls {
            if url.scheme?.lowercased() == "petdesk", url.host?.lowercased() == "settings" {
                let tab = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "tab" }?.value
                settings.show(tab: SettingsModel.Tab.allCases.first { "\($0)" == tab })
            } else if let command = PetCommand.parse(url) {
                perform(command)
            } else if let result = TaskResult.parse(url) {
                brain.taskFinished(result)
            } else if let update = AgentBoard.parse(url) {
                brain.agentUpdate(update)
            }
        }
    }

    /// Background reports from agents and the terminal hook, as opposed to links a person opens on purpose.
    private static func isStatusReport(_ url: URL) -> Bool {
        AgentBoard.parse(url) != nil || TaskResult.parse(url) != nil
    }

    @objc private func copyAgentPrompt() {
        copy(AgentSetup.prompt)
        InfoWindowController.show(InfoContent(
            hero: .icon("checkmark", .green),
            title: String(localized: "Промпт для агента скопирован"),
            subtitle: String(localized: "Вставьте его в Claude Code, Codex или другого агента — он сам подключит хуки PetDesk."),
            points: [
                InfoPoint(symbol: "lock.shield.fill", tint: .blue, title: String(localized: "Бережно с настройками"),
                          text: String(localized: "Агент сделает резервную копию, ничего не удалит из ваших хуков и проверит связь с питомцем.")),
                InfoPoint(symbol: "ellipsis.bubble.fill", tint: .purple, title: String(localized: "«…» — агент работает"),
                          text: String(localized: "Над питомцем висит облачко, пока агент думает.")),
                InfoPoint(symbol: "questionmark.bubble.fill", tint: .orange, title: String(localized: "«?» — ждёт вашего ответа"),
                          text: String(localized: "Питомец барабанит лапами, чтобы вы не забыли заглянуть.")),
                InfoPoint(symbol: "checkmark.bubble.fill", tint: .green, title: String(localized: "«✓» — готово"),
                          text: String(localized: "Агент закончил: конфетти и довольный питомец.")),
            ]))
    }

    @objc private func clearAgents() { brain.agents.clear() }

    // MARK: - Commands (petdesk://say, call, react)

    func perform(_ command: PetCommand) {
        startUp()
        switch command {
        case .say(let text): brain.say(text)
        case .react(let reaction): brain.react(reaction)
        case .call: summon()
        }
    }

    /// Shows the pet and brings it to the bottom-right of the screen with the pointer, if it is elsewhere.
    private func summon() {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }),
           !screen.visibleFrame.intersects(window.frame) {
            let v = screen.visibleFrame
            window.setFrameOrigin(CGPoint(x: v.maxX - window.frame.width - 24, y: v.minY + 12))
        }
        if !window.isVisible {
            showPet()
            defaults.set(false, forKey: Key.hidden)
        }
        brain.summoned()
    }

    // MARK: - Flow

    private func loadFlow() {
        flowTracker.day = defaults.string(forKey: Key.flowDay) ?? ""
        flowTracker.todaySeconds = defaults.double(forKey: Key.flowToday)
        flowTracker.bestSeconds = defaults.double(forKey: Key.flowBest)
    }

    private func saveFlow() {
        defaults.set(flowTracker.day, forKey: Key.flowDay)
        defaults.set(flowTracker.todaySeconds, forKey: Key.flowToday)
        defaults.set(flowTracker.bestSeconds, forKey: Key.flowBest)
    }

    private func flowKey() {
        handleFlow(flowTracker.keyPressed(at: Date()))
    }

    private func tickFlow() {
        handleFlow(flowTracker.tick(at: Date()))
    }

    private func handleFlow(_ change: FlowTracker.Change?) {
        guard let change else { return }
        switch change {
        case .entered:
            brain.inFlow = flag(Key.flowOn)
        case .left(let seconds):
            brain.inFlow = false
            if flag(Key.flowOn) {
                brain.flowEnded(after: seconds)
                if seconds >= 15 * 60 { life.apply(.taskOk) }
            }
        }
        saveFlow()
    }

    private static func minutesText(_ seconds: TimeInterval) -> String {
        let m = Int(seconds / 60)
        return m >= 60 ? String(localized: "\(m / 60) ч \(m % 60) мин") : String(localized: "\(m) мин")
    }

    // MARK: - Holidays and the daily gift

    private var seasonPreviewUntil: Date?

    private func tickSeason() {
        let now = Date()
        let today = FlowTracker.dayKey(now)
        if let until = seasonPreviewUntil, now < until { return }
        seasonPreviewUntil = nil
        guard flag(Key.seasons) else {
            brain.season = nil
            brain.gift = false
            brain.glowToday = false
            return
        }
        let season = Season.current(at: now, birthday: defaults.object(forKey: Key.firstSeen) as? Date)
        brain.season = season
        // A glow from yesterday's gift fades at midnight.
        if brain.glowToday && defaults.string(forKey: Key.giftOpenedDay) != today { brain.glowToday = false }

        let anyInput = CGEventType(rawValue: ~0) ?? .null
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        let around = idle < 30 && !brain.onCall && !brain.passwordGuard
        // Once a day, the first time you are around: a word for the season.
        if around, let season, defaults.string(forKey: Key.greetedDay) != today, let text = season.greeting(at: now) {
            defaults.set(today, forKey: Key.greetedDay)
            brain.say(text)
        }
        // The gift shows up in the afternoon, never in the middle of a call or flow.
        if !brain.gift, defaults.string(forKey: Key.giftOpenedDay) != today, now >= Surprise.time(on: now),
           around, !flowTracker.inFlow {
            brain.gift = true
        }
    }

    private func openGift() {
        defaults.set(FlowTracker.dayKey(Date()), forKey: Key.giftOpenedDay)
        brain.openGift(Surprise.allCases.randomElement()!)
    }

    // MARK: - Calendar

    private var calendarOn: Bool { defaults.bool(forKey: Key.calendar) && CalendarWatcher.hasAccess }

    @objc private func toggleCalendar() {
        if calendarOn {
            defaults.set(false, forKey: Key.calendar)
            calendar.stop()
            return
        }
        if CalendarWatcher.wasDenied {
            showCalendarDenied()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        calendar.requestAccess { [weak self] granted in
            guard let self, granted else { return }
            self.defaults.set(true, forKey: Key.calendar)
            self.calendar.start()
        }
    }

    /// Calendar access was turned off in System Settings: how to turn it back on.
    private func showCalendarDenied() {
        InfoWindowController.show(InfoContent(
            hero: .icon("calendar.badge.exclamationmark", .red),
            title: String(localized: "Нет доступа к календарю"),
            subtitle: String(localized: "Чтобы напоминать о встречах, PetDesk нужно видеть ваш календарь. Сейчас доступ запрещён."),
            points: [
                InfoPoint(symbol: "gearshape.fill", tint: .gray, title: String(localized: "Откройте Системные настройки"),
                          text: String(localized: "Конфиденциальность и безопасность → Календари.")),
                InfoPoint(symbol: "checkmark.circle.fill", tint: .green, title: String(localized: "Разрешите доступ PetDesk"),
                          text: String(localized: "Включите переключатель рядом с PetDesk.")),
                InfoPoint(symbol: "bell.fill", tint: .orange, title: String(localized: "Включите напоминания ещё раз"),
                          text: String(localized: "Настройки PetDesk → Подключения → «Напоминать о встречах за 5 минут».")),
            ],
            primary: String(localized: "Открыть настройки"),
            secondary: String(localized: "Отмена")),
            onPrimary: {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                    NSWorkspace.shared.open(url)
                }
            })
    }

    private func signClicked() {
        if let link = calendar.current?.link { NSWorkspace.shared.open(link) }
        calendar.dismissCurrent()
        if calendar.current == nil { brain.meeting = nil }
    }

    // MARK: - File shelf

    private func syncShelf() {
        brain.shelf = shelf.topIcon.map { (icon: $0, count: shelf.items.count) }
    }

    /// Calendar access, what is visible, and the next meeting: for checking why a sign did not show.
    private func calendarLines() -> [String] {
        var lines = [String(localized: "Календарь: \(CalendarWatcher.accessDescription)")]
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        if CalendarWatcher.hasAccess {
            let seen = calendar.visibility()
            lines.append(String(localized: "Видно календарей: \(seen.calendars), событий сегодня и завтра: \(seen.events)"))
        }
        if let m = calendar.current {
            lines.append(String(localized: "Сейчас: \(f.string(from: m.start)) — \(m.title.isEmpty ? String(localized: "встреча") : m.title)") + (m.link != nil ? String(localized: " · есть ссылка") : ""))
        } else if let next = calendar.nextMeeting() {
            lines.append(String(localized: "Следующая: \(f.string(from: next.start)) — \(next.title.isEmpty ? String(localized: "встреча") : next.title)"))
        } else if CalendarWatcher.hasAccess {
            lines.append(String(localized: "Встреч в ближайшие сутки нет"))
        }
        return lines
    }

    private func shelfMenu() -> NSMenuItem? {
        shelf.prune()
        guard !shelf.isEmpty else { return nil }
        let root = item(String(localized: "Полка"), nil, symbol: "tray.full")
        root.badge = NSMenuItemBadge(count: shelf.items.count)
        let menu = NSMenu()
        for (i, url) in shelf.items.enumerated().reversed() {
            let it = item(url.lastPathComponent, #selector(revealShelfItem(_:)))
            it.tag = i
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 16, height: 16)
            it.image = icon
            it.toolTip = url.path
            menu.addItem(it)
        }
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "Показать все в Finder"), #selector(revealShelf), symbol: "folder"))
        menu.addItem(item(String(localized: "Убрать всё с полки"), #selector(clearShelf), symbol: "trash"))
        root.submenu = menu
        return root
    }

    @objc private func revealShelfItem(_ sender: NSMenuItem) {
        guard shelf.items.indices.contains(sender.tag) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([shelf.items[sender.tag]])
    }

    @objc private func revealShelf() { NSWorkspace.shared.activateFileViewerSelecting(shelf.items) }
    @objc private func clearShelf() { shelf.removeAll() }

    // MARK: - Mood, energy, growth

    private func startLife() {
        loadFlow()
        life.enabled = flag(Key.life)
        life.load(petId: currentPet.id)
        life.onGrow = { [weak self] stage in self?.brain.grewUp(to: stage) }
        life.onBreakEnded = { [weak self] in self?.brain.breakEnded() }
        brain.onLifeEvent = { [weak self] event in self?.life.apply(event) }
        brain.onTap = { [weak self] in self?.life.tapped() }
        tickLife()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.tickLife() }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        lifeTimer = timer
        // Saved every half minute and when the Mac sleeps or the app quits.
        let saver = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.life.save() }
        RunLoop.main.add(saver, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.life.save()
        }
    }

    private func tickLife() {
        tickFlow()
        tickSeason()
        let anyInput = CGEventType(rawValue: ~0) ?? .null
        life.tick(idle: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput))
        syncVitals()
    }

    private func syncVitals() {
        guard life.enabled else { brain.vitals = nil; return }
        let l = life.life
        brain.vitals = Vitals(stage: l.stage, form: l.form, mood: l.mood, energy: l.energy, workStreak: l.workStreak)
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Quit right after a launch by a status report: nothing was loaded, so there is nothing to save.
        guard started else { return }
        life.save()
        saveFlow()
    }

    @objc private func restartLife() {
        let l = life.life
        let points = Self.number.string(from: NSNumber(value: l.points)) ?? "\(l.points)"
        var lost = [
            InfoPoint(symbol: "leaf.fill", tint: .green,
                      title: l.stage == .baby ? String(localized: "Очки роста обнулятся") : String(localized: "Снова станет малышом"),
                      text: String(localized: "Сейчас: \(l.stage.title.lowercased()), \(points) очков роста. Счёт начнётся с нуля.")),
        ]
        if let form = l.form {
            lost.append(InfoPoint(symbol: "sparkles", tint: .yellow, title: String(localized: "Редкая форма пропадёт"),
                                  text: String(localized: "Сейчас он \(form.title). Форма решится заново, когда питомец снова вырастет.")))
        }
        lost.append(InfoPoint(symbol: "exclamationmark.triangle.fill", tint: .red, title: String(localized: "Отменить нельзя"),
                              text: String(localized: "Очки роста, настроение и бодрость начнутся заново, вернуть их не получится.")))
        let petId = currentPet.id
        InfoWindowController.show(InfoContent(
            hero: .icon("arrow.counterclockwise", .red),
            title: String(localized: "Начать рост заново?"),
            subtitle: String(localized: "Только для питомца «\(currentPet.name)», остальные растут как прежде."),
            points: lost,
            primary: String(localized: "Начать заново"),
            secondary: String(localized: "Отмена"),
            primaryTint: .red,
            destructive: true),
            onPrimary: { [weak self] in
                // The pet may have been switched while the window was open.
                guard let self, self.currentPet.id == petId else { return }
                self.life.reset()
                self.syncVitals()
            })
    }

    private static let number: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        return f
    }()

    private func lifeLines() -> [String] {
        let l = life.life
        var lines: [String] = []
        var stage = l.stage.title
        if let form = l.form { stage += ", \(form.title)" }
        lines.append(stage)
        lines.append(Self.growthCaption(l))
        let keys = Self.number.string(from: NSNumber(value: l.keystrokes)) ?? "\(l.keystrokes)"
        let taps = Self.number.string(from: NSNumber(value: l.taps)) ?? "\(l.taps)"
        lines.append(String(localized: "Нажатий клавиш: \(keys) · тапов по питомцу: \(taps)"))
        let minutes = Int(l.workStreak / 60)
        if minutes >= 50 { lines.append(String(localized: "Без перерыва \(minutes) мин — пора отдохнуть")) }
        return lines
    }

    // MARK: - Terminal (petdesk://task?status=ok|fail)

    @objc private func copyZshHook() { copyHook(TerminalHook.zsh, file: "~/.zshrc") }
    @objc private func copyBashHook() { copyHook(TerminalHook.bash, file: "~/.bashrc") }
    @objc private func copyFishHook() { copyHook(TerminalHook.fish, file: "~/.config/fish/config.fish") }

    private func copyHook(_ hook: String, file: String) {
        copy(hook)
        InfoWindowController.show(InfoContent(
            hero: .icon("checkmark", .green),
            title: String(localized: "Хук для терминала скопирован"),
            subtitle: String(localized: "Вставьте его в конец файла \(file) и откройте новую вкладку терминала."),
            points: [
                InfoPoint(symbol: "timer", tint: .orange, title: String(localized: "Команды дольше \(TerminalHook.minSeconds) секунд"),
                          text: String(localized: "Прошла — питомец радуется, упала — расстраивается.")),
                InfoPoint(symbol: "eye.slash.fill", tint: .blue, title: String(localized: "Только имя команды"),
                          text: String(localized: "Питомцу передаётся первое слово (например, npm), без аргументов. Редакторы, ssh, tmux и агенты не считаются.")),
            ],
            snippet: InfoSnippet(caption: String(localized: "Для CI, деплоя и своих скриптов"),
                                 code: "open -g \"petdesk://task?status=ok&name=deploy\"")))
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    // MARK: - Input permission

    private func startInput() {
        if input.start() { inputStarted(); return }
        // Permission not granted yet: keep trying quietly until the user flips the switch.
        guard retryTimer == nil else { return }
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.input.start() {
                self.inputStarted()
                // macOS creates the listener for a permission granted while the app runs, but delivers
                // key presses to it only after a relaunch.
                self.relaunch()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    private func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
            guard error == nil else { return }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    private func inputStarted() {
        retryTimer?.invalidate()
        retryTimer = nil
        defaults.set(true, forKey: Key.inputGranted)
    }

    /// The pet listened to the keyboard before and cannot now. macOS ties the permission to the app's signature,
    /// and when a new version is signed differently it keeps the old entry: the switch in System Settings
    /// still looks on, and asking again shows no prompt. Only removing the entry lets the app ask anew.
    private func showInputAccessLost() {
        defaults.set(false, forKey: Key.inputGranted)
        InfoWindowController.show(InfoContent(
            hero: .icon("keyboard.fill", .orange),
            title: String(localized: "Я перестал видеть, что ты печатаешь"),
            subtitle: String(localized: "macOS сбросила разрешение «Мониторинг ввода» после обновления. Переключатель у PetDesk при этом может выглядеть включённым."),
            points: [
                InfoPoint(symbol: "minus.circle.fill", tint: .red, title: String(localized: "Удали PetDesk из списка"),
                          text: String(localized: "В «Мониторинге ввода» выдели PetDesk и нажми «−» под списком.")),
                InfoPoint(symbol: "checkmark.circle.fill", tint: .green, title: String(localized: "Разреши заново"),
                          text: String(localized: "Вернись в меню питомца, выбери «Разрешить реакцию на клавиатуру…» и включи переключатель в запросе. Я сам перезапущусь и начну реагировать.")),
            ],
            primary: String(localized: "Открыть настройки"),
            secondary: String(localized: "Позже")),
            onPrimary: { InputMonitor.openSystemSettings() })
    }

    private func showOnboarding() {
        let stage = PreviewStageView()
        stage.pet = currentPet
        stage.transparent = true
        stage.play(.hello)
        InfoWindowController.show(InfoContent(
            hero: .pet(stage),
            title: String(localized: "Привет! Я буду жить у тебя на рабочем столе"),
            subtitle: String(localized: "Чтобы я реагировал, когда ты печатаешь, macOS попросит разрешение «Мониторинг ввода»."),
            points: [
                InfoPoint(symbol: "keyboard.fill", tint: .blue, title: String(localized: "Вижу только сам факт нажатия"),
                          text: String(localized: "Не знаю, какие клавиши ты нажимаешь. Ничего не записывается и никуда не отправляется.")),
                InfoPoint(symbol: "lock.fill", tint: .indigo, title: String(localized: "Не подглядываю за паролями"),
                          text: String(localized: "Когда ты вводишь пароль, я закрываю глаза, а macOS вообще перестаёт передавать мне нажатия.")),
                InfoPoint(symbol: "hand.tap.fill", tint: .orange, title: String(localized: "Как со мной обращаться"),
                          text: String(localized: "Перетащи, чтобы подвинуть. Поводи мышкой, чтобы погладить, тапни — подпрыгну. Меню — правый клик или лапка в строке меню.")),
            ],
            primary: String(localized: "Разрешить"),
            secondary: String(localized: "Позже")),
            onPrimary: { [weak self] in
                self?.defaults.set(true, forKey: Key.onboarded)
                if !InputMonitor.requestAccess() { InputMonitor.openSystemSettings() }
                self?.startInput()
            },
            onSecondary: { [weak self] in
                self?.defaults.set(true, forKey: Key.onboarded)
                self?.startInput()
            })
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(MenuHeaderView.menuItem(headerInfo()))
        menu.addItem(.separator())

        if !input.isRunning {
            let access = item(String(localized: "Разрешить реакцию на клавиатуру…"), #selector(grantAccess), symbol: "exclamationmark.triangle.fill")
            menu.addItem(access)
            menu.addItem(.separator())
        }

        menu.addItem(petsMenu())
        if let shelfItem = shelfMenu() { menu.addItem(shelfItem) }
        menu.addItem(item(window.isVisible ? String(localized: "Спрятать питомца") : String(localized: "Показать питомца"), #selector(toggleVisible),
                          symbol: window.isVisible ? "eye.slash" : "eye"))
        menu.addItem(.separator())
        if updater.isAvailable {
            let update = updater.hasPendingUpdate
                ? item(String(localized: "Доступно обновление…"), #selector(checkForUpdates), symbol: "arrow.down.circle.fill")
                : item(String(localized: "Проверить обновления…"), #selector(checkForUpdates), symbol: "arrow.down.circle")
            menu.addItem(update)
        }
        menu.addItem(item(String(localized: "Настройки…"), #selector(openSettings), key: ",", symbol: "gearshape"))
        menu.addItem(item(String(localized: "Выйти из PetDesk"), #selector(quit), key: "q", symbol: "power"))
    }

    private func headerInfo() -> MenuHeaderInfo {
        let pet = currentPet
        guard life.enabled else {
            return MenuHeaderInfo(name: pet.name, thumbnail: PetThumbnail.image(pet, size: 88),
                                  subtitle: window.isVisible ? String(localized: "На рабочем столе") : String(localized: "Спрятан"), growth: nil,
                                  mood: nil, energy: nil, warning: nil, flow: flowLine())
        }
        let l = life.life
        var subtitle = l.stage.title
        if let form = l.form { subtitle += " · \(form.title)" }
        if !window.isVisible { subtitle += String(localized: " · спрятан") }
        let growth = MenuHeaderInfo.Growth(stage: l.stage.title, progress: l.growth, caption: Self.growthCaption(l))
        let minutes = Int(l.workStreak / 60)
        return MenuHeaderInfo(name: pet.name, thumbnail: PetThumbnail.image(pet, stage: l.stage, size: 88),
                              subtitle: subtitle, growth: growth, mood: l.mood, energy: l.energy,
                              warning: minutes >= 50 ? String(localized: "Без перерыва \(minutes) мин — пора отдохнуть") : nil,
                              flow: flowLine())
    }

    /// "1 234 из 15 000 очков роста до «Подросток»", or the total once grown up.
    private static func growthCaption(_ l: PetLife) -> String {
        let points = number.string(from: NSNumber(value: l.points)) ?? "\(l.points)"
        guard let next = l.stage.next else { return String(localized: "\(points) очков роста за всё время") }
        let goal = number.string(from: NSNumber(value: next.threshold)) ?? "\(next.threshold)"
        return String(localized: "\(points) из \(goal) очков роста до «\(next.title)»")
    }

    private func flowLine() -> String? {
        guard flag(Key.flowOn), flowTracker.todaySeconds >= 60 else { return nil }
        return String(localized: "В потоке сегодня \(Self.minutesText(flowTracker.todaySeconds))")
    }

    private func petsMenu() -> NSMenuItem {
        let root = item(String(localized: "Сменить питомца"), nil, symbol: "pawprint")
        let menu = NSMenu()
        for (i, pet) in pets.enumerated() {
            let it = item(pet.name, #selector(selectPet(_:)))
            it.tag = i
            it.state = pet.id == currentPet.id ? .on : .off
            it.image = PetThumbnail.image(pet, size: 22)
            menu.addItem(it)
        }
        // For people who make their own pets: shown only with Option held while opening the menu.
        if NSEvent.modifierFlags.contains(.option) {
            menu.addItem(.separator())
            menu.addItem(item(String(localized: "Открыть папку питомцев"), #selector(openPetsFolder), symbol: "folder"))
        }
        root.submenu = menu
        return root
    }

    private func item(_ title: String, _ action: Selector?, key: String = "", symbol: String? = nil) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        if let symbol { it.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return it
    }

    @objc private func grantAccess() {
        if !InputMonitor.requestAccess() { InputMonitor.openSystemSettings() }
        startInput()
    }

    @objc private func selectPet(_ sender: NSMenuItem) {
        defaults.set(pets[sender.tag].id, forKey: Key.pet)
        view.pet = currentPet
        life.load(petId: currentPet.id)
        syncVitals()
    }

    @objc private func openPetsFolder() {
        NSWorkspace.shared.open(PetLibrary.userFolder)
    }

    @objc private func toggleGuard() {
        defaults.set(!guardEnabled, forKey: Key.guardOn)
        brain.passwordGuard = password.isActive && guardEnabled
    }

    @objc private func openSettings() { settings.show() }

    @objc private func checkForUpdates() { updater.checkForUpdates() }

    func menuDidClose(_ menu: NSMenu) { settings.refresh() }

    private func setFlag(_ key: String, _ on: Bool) {
        defaults.set(on, forKey: key)
        switch key {
        case Key.streak: brain.streakEnabled = on
        case Key.macReactions: brain.macReactions = on
        case Key.agents: brain.agentsEnabled = on
        case Key.tasks: brain.tasksEnabled = on
        case Key.music: if on { sound.start() } else { sound.stop() }
        case Key.copy: if on { clipboard.start() } else { clipboard.stop() }
        case Key.flowOn: brain.inFlow = on && flowTracker.inFlow
        case Key.seasons: tickSeason()
        case Key.life: life.enabled = on; syncVitals()
        case Key.callQuiet: if on { calls.start() } else { calls.stop() }
        case Key.hideFromCapture: applyCaptureVisibility()
        default: break
        }
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func toggleVisible() {
        if window.isVisible { window.orderOut(nil) } else { showPet() }
        defaults.set(!window.isVisible, forKey: Key.hidden)
    }

    /// Brings the hidden pet back on the Space you are looking at. A stationary window ordered in again
    /// over a full-screen app can stay off screen until the next Space switch, so it joins the current
    /// Space as an ordinary window first and becomes stationary again once it is on screen.
    private func showPet() {
        let behavior = window.collectionBehavior
        window.collectionBehavior = behavior.subtracting(.stationary).union(.moveToActiveSpace).subtracting(.canJoinAllSpaces)
        window.orderFrontRegardless()
        window.collectionBehavior = behavior
        view.needsDisplay = true
        window.displayIfNeeded()
    }

    @objc private func quit() {
        defaults.set(true, forKey: Key.quitByUser)
        NSApp.terminate(nil)
    }

    // MARK: - Window size & position

    private func applyCaptureVisibility() {
        window.sharingType = flag(Key.hideFromCapture) ? .none : .readOnly
    }

    private func applySize() {
        let s = size.scale
        let newSize = CGSize(width: PetRenderer.stage.width * s, height: PetRenderer.stage.height * s)
        let old = window.frame
        // keep the bottom-center in place when resizing
        let origin = CGPoint(x: old.midX - newSize.width / 2, y: old.minY)
        window.setFrame(CGRect(origin: origin, size: newSize), display: true)
        view.frame = CGRect(origin: .zero, size: newSize)
    }

    private func restorePosition() {
        if defaults.object(forKey: Key.originX) != nil {
            if defaults.integer(forKey: Key.layout) < 2 {
                // The window grew side margins for effects: keep the pet where it stood.
                defaults.set(defaults.double(forKey: Key.originX) - PetRenderer.margin.side * size.scale, forKey: Key.originX)
            }
            defaults.set(2, forKey: Key.layout)
            let origin = CGPoint(x: defaults.double(forKey: Key.originX), y: defaults.double(forKey: Key.originY))
            let frame = CGRect(origin: origin, size: window.frame.size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
                window.setFrameOrigin(origin)
                return
            }
        }
        let screen = NSScreen.main?.visibleFrame ?? .zero
        window.setFrameOrigin(CGPoint(x: screen.maxX - window.frame.width - 24, y: screen.minY + 12))
    }

    func windowDidMove(_ notification: Notification) {
        defaults.set(window.frame.minX, forKey: Key.originX)
        defaults.set(window.frame.minY, forKey: Key.originY)
    }
}

// MARK: - Settings window

extension AppDelegate: SettingsHost {
    var allPets: [Pet] { pets }
    var selectedPetId: String { currentPet.id }

    func choosePet(_ id: String) {
        guard let pet = pets.first(where: { $0.id == id }) else { return }
        defaults.set(pet.id, forKey: Key.pet)
        view.pet = pet
        life.load(petId: pet.id)
        syncVitals()
    }

    var selectedSize: PetSize { size }

    func chooseSize(_ size: PetSize) {
        defaults.set(size.rawValue, forKey: Key.size)
        applySize()
    }

    private func key(for setting: Setting) -> String? {
        switch setting {
        case .streak: Key.streak
        case .macReactions: Key.macReactions
        case .agents: Key.agents
        case .tasks: Key.tasks
        case .seasons: Key.seasons
        case .flow: Key.flowOn
        case .copy: Key.copy
        case .music: Key.music
        case .callQuiet: Key.callQuiet
        case .hideFromCapture: Key.hideFromCapture
        case .life: Key.life
        case .calendar, .passwordGuard, .login, .visible: nil
        }
    }

    func isOn(_ setting: Setting) -> Bool {
        switch setting {
        case .calendar: calendarOn
        case .passwordGuard: guardEnabled
        case .login: SMAppService.mainApp.status == .enabled
        case .visible: window.isVisible
        default: key(for: setting).map(flag) ?? false
        }
    }

    func set(_ setting: Setting, _ on: Bool) {
        guard on != isOn(setting) else { return }
        switch setting {
        case .calendar: toggleCalendar()
        case .passwordGuard: toggleGuard()
        case .login: toggleLogin()
        case .visible: toggleVisible()
        default: if let key = key(for: setting) { setFlag(key, on) }
        }
    }

    func run(_ action: SettingsAction) {
        switch action {
        case .copyAgentPrompt: copyAgentPrompt()
        case .copyHook(let shell):
            switch shell {
            case "bash": copyBashHook()
            case "fish": copyFishHook()
            default: copyZshHook()
            }
        case .restartLife: restartLife()
        case .openPetsFolder: openPetsFolder()
        case .grantAccess: grantAccess()
        case .clearAgents: clearAgents()
        case .donate: NSWorkspace.shared.open(Links.donate)
        }
    }

    func settingsStatus() -> SettingsStatus {
        var status = SettingsStatus()
        status.keyboardAccess = input.isRunning
        if life.enabled {
            status.life = lifeLines()
            let l = life.life
            status.meters = LifeMeters(growth: l.growth, mood: l.mood, energy: l.energy)
        }
        if brain.bestCombo > 0 { status.bestCombo = String(localized: "Рекорд: ×\(brain.bestCombo)") }
        tickFlow()
        status.flow = String(localized: "В потоке сегодня: \(Self.minutesText(flowTracker.todaySeconds))")
            + (flowTracker.bestSeconds > flowTracker.todaySeconds ? String(localized: " · рекорд: \(Self.minutesText(flowTracker.bestSeconds))") : "")
        if flag(Key.seasons) {
            let now = Date()
            if let season = Season.current(at: now, birthday: defaults.object(forKey: Key.firstSeen) as? Date) {
                status.season = String(localized: "Сейчас: \(season.title)")
            }
            if defaults.string(forKey: Key.giftOpenedDay) == FlowTracker.dayKey(now) {
                status.gift = String(localized: "Подарок сегодня уже открыт")
            } else if brain.gift {
                status.gift = String(localized: "Подарок ждёт на клавиатуре")
            } else {
                let f = DateFormatter()
                f.dateFormat = "HH:mm"
                status.gift = String(localized: "Подарок появится после \(f.string(from: Surprise.time(on: now)))")
            }
        }
        status.calendar = calendarLines()
        status.agentsShown = !brain.agents.entries.isEmpty
        return status
    }

    var currentVitals: Vitals? { brain.vitals }
    var currentSeason: Season? { brain.season }
}

extension AppDelegate: NSMenuItemValidation {
    /// Menus auto-enable their items: only the update check can be unavailable (one is already running).
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action == #selector(checkForUpdates) ? updater.canCheck : true
    }
}
