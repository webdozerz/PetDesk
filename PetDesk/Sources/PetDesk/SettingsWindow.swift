import AppKit
import SwiftUI

/// The settings window: a live pet on the left, every setting on the right.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let model: SettingsModel
    private var window: NSWindow?
    private var refreshTimer: Timer?

    init(host: SettingsHost) {
        model = SettingsModel(host: host)
    }

    func show(tab: SettingsModel.Tab? = nil) {
        if let tab { model.tab = tab }
        if window == nil {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 880, height: 760),
                                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.title = "PetDesk"
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            let hosting = NSHostingController(rootView: SettingsView(model: model))
            // The window decides its size; the view fills it, title bar included.
            hosting.sizingOptions = []
            window.contentViewController = hosting
            // Full-size content: the view runs under the title bar, so this is the whole window.
            window.setContentSize(CGSize(width: 880, height: 760))
            window.center()
            window.delegate = self
            self.window = window
        }
        model.refresh()
        model.stage.play(.hello)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        // Today's numbers (flow minutes, keystrokes) change while the window is open.
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.model.refresh() }
    }

    func refresh() { model.refresh() }

    func windowWillClose(_ notification: Notification) {
        refreshTimer?.invalidate()
        refreshTimer = nil
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 300)
                .background(.background.secondary)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(tab: model.tab)
                    .padding(.horizontal, 28)
                    .padding(.top, 44)
                    .padding(.bottom, 2)
                Form {
                    switch model.tab {
                    case .pet: PetTab(model: model)
                    case .reactions: ReactionsTab(model: model)
                    case .integrations: IntegrationsTab(model: model)
                    case .system: SystemTab(model: model)
                    }
                }
                .formStyle(.grouped)
                .id(model.tab)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            preview
            VStack(spacing: 2) {
                ForEach(SettingsModel.Tab.allCases) { tab in
                    SidebarRow(tab: tab, selected: model.tab == tab) { model.tab = tab }
                }
            }
            Spacer(minLength: 0)
            Text("Наведите на питомца, чтобы примерить его, или нажмите ▶︎ у реакции. Питомца можно погладить и тыкнуть.")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            donate
        }
        .padding(.horizontal, 14)
        .padding(.top, 40)
        .padding(.bottom, 16)
    }

    /// Always in sight, whichever tab is open.
    private var donate: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconTile(symbol: "heart.fill", tint: .pink)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Нравится PetDesk?").font(.system(size: 13, weight: .semibold))
                    Text("Поддержите автора донатом").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Button { model.run(.donate) } label: {
                Label("Отблагодарить автора", systemImage: "heart.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill(.pink, prominent: true))
        }
        .padding(12)
        .background(SwiftUI.Color.pink.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(SwiftUI.Color.pink.opacity(0.2), lineWidth: 0.5))
    }

    private var preview: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(spacing: 10) {
            PreviewStage(view: model.stage)
                .frame(width: 272, height: 296)
                .clipShape(shape)
                .overlay(shape.strokeBorder(.separator.opacity(0.6)))
            HStack(spacing: 8) {
                PillPicker(options: PreviewStageView.Background.allCases, selection: $model.background) { bg in
                    Image(systemName: bg.symbol).help("Фон: \(bg.title.lowercased())")
                }
                Menu {
                    Picker("Возраст", selection: $model.age) {
                        Text("Как сейчас").tag(PetLife.Stage?.none)
                        Divider()
                        Text("Малыш").tag(PetLife.Stage?.some(.baby))
                        Text("Подросток").tag(PetLife.Stage?.some(.teen))
                        Text("Взрослый").tag(PetLife.Stage?.some(.adult))
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(model.age?.title ?? String(localized: "Как сейчас"), systemImage: "birthday.cake")
                        .font(.system(size: 12, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.visible)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(.quaternary.opacity(0.6), in: Capsule())
                .help("Возраст в превью")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Look

extension SettingsModel.Tab {
    var symbol: String {
        switch self {
        case .pet: "pawprint.fill"
        case .reactions: "sparkles"
        case .integrations: "puzzlepiece.extension.fill"
        case .system: "gearshape.fill"
        }
    }
    var tint: SwiftUI.Color {
        switch self {
        case .pet: .orange
        case .reactions: .pink
        case .integrations: .blue
        case .system: .gray
        }
    }
    var subtitle: String {
        switch self {
        case .pet: String(localized: "Кто живёт на рабочем столе, какого он размера и как растёт")
        case .reactions: String(localized: "Как питомец отзывается на вашу работу и на Mac")
        case .integrations: String(localized: "ИИ-агенты, терминал и календарь")
        case .system: String(localized: "Видимость, запись экрана и автозапуск")
        }
    }
}

extension PreviewStageView.Background {
    var symbol: String {
        switch self {
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        case .clear: "square.dashed"
        }
    }
}

extension Setting {
    /// The icon tile next to the setting, as in System Settings.
    var look: (symbol: String, tint: SwiftUI.Color) {
        switch self {
        case .life: ("leaf.fill", .green)
        case .streak: ("flame.fill", .orange)
        case .flow: ("wind", .teal)
        case .copy: ("doc.on.clipboard.fill", .indigo)
        case .music: ("music.note", .pink)
        case .macReactions: ("laptopcomputer", .gray)
        case .callQuiet: ("video.fill", .green)
        case .passwordGuard: ("lock.fill", .blue)
        case .seasons: ("gift.fill", .red)
        case .agents: ("bubble.left.and.text.bubble.right.fill", .purple)
        case .tasks: ("terminal.fill", .black)
        case .calendar: ("calendar", .red)
        case .visible: ("eye.fill", .blue)
        case .hideFromCapture: ("rectangle.dashed.badge.record", .purple)
        case .login: ("power", .gray)
        }
    }
}

/// A rounded square with a white symbol, like the icons in System Settings.
struct IconTile: View {
    let symbol: String
    let tint: SwiftUI.Color
    var size: CGFloat = 26

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 1, y: 0.5)
    }
}

private struct SidebarRow: View {
    let tab: SettingsModel.Tab
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                IconTile(symbol: tab.symbol, tint: tab.tint, size: 24)
                Text(tab.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(selected ? AnyShapeStyle(.selection.opacity(0.9)) : AnyShapeStyle(hover ? AnyShapeStyle(.quaternary.opacity(0.6)) : AnyShapeStyle(.clear)),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

private struct TabHeader: View {
    let tab: SettingsModel.Tab

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: tab.symbol, tint: tab.tint, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.title).font(.title2.weight(.bold))
                Text(tab.subtitle).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Buttons

/// The settings' own buttons: a soft capsule tinted with a color, brighter under the pointer, pressed in on click.
/// `prominent` fills it with the color for the one main action on a screen.
struct PillButtonStyle: ButtonStyle {
    var tint: SwiftUI.Color = .accentColor
    var prominent = false
    var mono = false

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, tint: tint, prominent: prominent, mono: mono)
    }

    struct PillBody: View {
        let configuration: Configuration
        let tint: SwiftUI.Color
        let prominent: Bool
        let mono: Bool
        @State private var hover = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium, design: mono ? .monospaced : .default))
                .labelStyle(PillLabelStyle())
                .lineLimit(1)
                .foregroundStyle(prominent ? SwiftUI.Color.white : tint)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(Capsule().fill(fill))
                .overlay(Capsule().strokeBorder(tint.opacity(prominent ? 0 : 0.22), lineWidth: 0.5))
                .contentShape(Capsule())
                .focusEffectDisabled()
                .scaleEffect(configuration.isPressed ? 0.96 : 1)
                .opacity(enabled ? 1 : 0.45)
                .animation(.easeOut(duration: 0.12), value: hover)
                .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
                .onHover { hover = $0 }
        }

        private var fill: AnyShapeStyle {
            if prominent {
                return AnyShapeStyle(tint.gradient.opacity(configuration.isPressed ? 0.8 : hover ? 0.92 : 1))
            }
            return AnyShapeStyle(tint.opacity(configuration.isPressed ? 0.26 : hover ? 0.19 : 0.12))
        }
    }
}

struct PillLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 10.5, weight: .semibold))
            configuration.title
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static func pill(_ tint: SwiftUI.Color, prominent: Bool = false, mono: Bool = false) -> PillButtonStyle {
        PillButtonStyle(tint: tint, prominent: prominent, mono: mono)
    }
}

/// A segmented choice drawn as a capsule with a sliding thumb.
private struct PillPicker<Value: Hashable, Item: View>: View {
    let options: [Value]
    @Binding var selection: Value
    @ViewBuilder var item: (Value) -> Item
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let on = option == selection
                Button { withAnimation(.snappy(duration: 0.22)) { selection = option } } label: {
                    item(option)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? SwiftUI.Color.primary : SwiftUI.Color.secondary)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 26, minHeight: 22)
                        .background {
                            if on {
                                Capsule().fill(.background)
                                    .shadow(color: .black.opacity(0.15), radius: 1.5, y: 1)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(3)
        .background(.quaternary.opacity(0.6), in: Capsule())
    }
}

// MARK: - Rows

/// A setting: icon, title, what it does, a button that acts it out in the preview, and the switch.
private struct SettingRow<Extra: View>: View {
    @ObservedObject var model: SettingsModel
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let setting: Setting
    var demo: PreviewDemo?
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: setting.look.symbol, tint: setting.look.tint)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                extra()
            }
            Spacer(minLength: 8)
            if let demo {
                PlayButton { model.play(demo) }
            }
            Toggle("", isOn: model.binding(setting))
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.vertical, 3)
    }
}

extension SettingRow where Extra == EmptyView {
    init(model: SettingsModel, title: LocalizedStringKey, detail: LocalizedStringKey, setting: Setting, demo: PreviewDemo? = nil) {
        self.init(model: model, title: title, detail: detail, setting: setting, demo: demo, extra: { EmptyView() })
    }
}

/// Acts the setting out in the preview.
private struct PlayButton: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "play.fill")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(hover ? SwiftUI.Color.white : SwiftUI.Color.accentColor)
                .frame(width: 24, height: 24)
                .background(Circle().fill(hover ? AnyShapeStyle(SwiftUI.Color.accentColor.gradient)
                                                 : AnyShapeStyle(SwiftUI.Color.accentColor.opacity(0.13))))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.12), value: hover)
        .help("Показать в превью")
    }
}

private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

private struct Note: View {
    let text: String
    var symbol: String?
    var body: some View {
        if let symbol {
            Label(text, systemImage: symbol).font(.callout).foregroundStyle(.secondary)
        } else {
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
    }
}

/// A row of buttons that only act something out in the preview.
private struct ChipRow<Content: View>: View {
    let title: LocalizedStringKey
    var symbol = "wand.and.stars"
    @ViewBuilder var content: () -> Content

    var body: some View {
        // Side by side when the buttons fit, otherwise the buttons go under the title.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label
                Spacer(minLength: 8)
                HStack(spacing: 6) { content() }.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                label
                HStack(spacing: 6) { content() }.fixedSize()
            }
        }
        .buttonStyle(.pill)
    }

    private var label: some View {
        Label(title, systemImage: symbol).foregroundStyle(.secondary)
    }
}

// MARK: - Tabs

/// A pet in the list: a click chooses it, hovering shows it in the preview.
private struct PetCard: View {
    @ObservedObject var model: SettingsModel
    let pet: Pet
    @State private var hover = false

    private var selected: Bool { pet.id == model.petId }

    var body: some View {
        Button { model.choosePet(pet.id) } label: { card }
            .buttonStyle(.plain)
            .onHover { inside in
                hover = inside
                if inside { model.hoverPetId = pet.id } else if model.hoverPetId == pet.id { model.hoverPetId = nil }
            }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 6) {
            if let image = model.thumbnails[pet.id] {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(height: 74)
                    .scaleEffect(hover && !selected ? 1.05 : 1)
            }
            Text(pet.name)
                .font(.caption.weight(selected ? .semibold : .regular))
                .lineLimit(1)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(shape.fill(selected ? AnyShapeStyle(SwiftUI.Color.accentColor.opacity(0.14))
                                        : AnyShapeStyle(.quaternary.opacity(hover ? 0.8 : 0.4))))
        .overlay(shape.strokeBorder(selected ? SwiftUI.Color.accentColor : .clear, lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, SwiftUI.Color.accentColor)
                    .font(.system(size: 16))
                    .padding(6)
            }
        }
        .contentShape(shape)
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

private struct PetTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                ForEach(model.pets, id: \.id) { pet in
                    PetCard(model: model, pet: pet)
                }
            }
            .padding(.vertical, 4)
            HStack {
                Label("Размер на экране", systemImage: "arrow.up.left.and.arrow.down.right")
                Spacer()
                PillPicker(options: PetSize.allCases, selection: Binding(get: { model.size }, set: { model.chooseSize($0) })) {
                    Text($0.title)
                }
            }
        }
        Section("Рост и настроение") {
            SettingRow(model: model, title: "Растёт и устаёт вместе с вами",
                       detail: "Растёт, пока вы печатаете и тапаете по нему: нажатие клавиши — 1 очко роста, тап — \(PetLife.tapPoints) (до \(PetLife.tapsPerDay) тапов в день). Устаёт без перерывов и ночью, радуется перерывам и поглаживаниям. Выключено — всегда взрослый и бодрый.",
                       setting: .life)
            if model.values[.life] == true {
                if let meters = model.status.meters {
                    VStack(alignment: .leading, spacing: 8) {
                        StatMeter(symbol: "leaf.fill", label: "Рост", value: meters.growth, color: .green,
                                  text: (Double(Int((meters.growth * 100).rounded(.down))) / 100).formatted(.percent))
                        StatMeter(symbol: "heart.fill", label: "Настроение", value: meters.mood, color: .pink,
                                  text: (Double(Int((meters.mood * 100).rounded())) / 100).formatted(.percent))
                        StatMeter(symbol: "bolt.fill", label: "Бодрость", value: meters.energy, color: .orange,
                                  text: (Double(Int((meters.energy * 100).rounded())) / 100).formatted(.percent))
                        ForEach(model.status.life, id: \.self) { Note(text: $0) }
                    }
                    .padding(.vertical, 4)
                }
                ChipRow(title: "Как растёт") {
                    Button("Малыш") { model.grow(to: .baby) }
                    Button("Подросток") { model.grow(to: .teen) }
                    Button("Взрослый") { model.grow(to: .adult) }
                }
                HStack {
                    Spacer()
                    Button(role: .destructive) { model.run(.restartLife) } label: {
                        Label("Начать рост заново…", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(.pill(.red))
                }
            }
        }
    }
}

private struct ReactionsTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Section("Пока вы работаете") {
            SettingRow(model: model, title: "В ударе: комбо и огонь",
                       detail: "Быстрая печать разгоняет счётчик, на ×50 загорается клавиатура.",
                       setting: .streak, demo: .combo) {
                if let best = model.status.bestCombo { Note(text: best, symbol: "trophy") }
            }
            SettingRow(model: model, title: "Аура в потоке",
                       detail: "После 10 минут ровной печати вокруг питомца загорается спокойная аура.",
                       setting: .flow, demo: .flow) {
                Note(text: model.status.flow, symbol: "clock")
            }
            SettingRow(model: model, title: "Ловить скопированное",
                       detail: "Ловит листок, когда вы что-то копируете. Что скопировано, PetDesk не читает.",
                       setting: .copy, demo: .copy)
            SettingRow(model: model, title: "Танцевать под музыку",
                       detail: "Покачивается, когда Mac играет звук. PetDesk не слушает звук, только видит, что он идёт.",
                       setting: .music, demo: .music)
        }
        Section("Mac") {
            SettingRow(model: model, title: "Замечать, что происходит с Mac",
                       detail: "Просыпается вместе с Mac, радуется зарядке, переживает за батарею и потеет, когда Mac горячий.",
                       setting: .macReactions, demo: .mac)
            SettingRow(model: model, title: "Затихать во время созвона",
                       detail: "Когда заняты микрофон или камера, не прыгает и не искрит. PetDesk не слушает и не смотрит.",
                       setting: .callQuiet, demo: .call)
            SettingRow(model: model, title: "Закрывать глаза на пароле",
                       detail: "Пока вы вводите пароль, питомец закрывает глаза лапками, а нажатия не считаются.",
                       setting: .passwordGuard, demo: .password)
        }
        Section("Праздники и сюрпризы") {
            SettingRow(model: model, title: "Наряжаться к праздникам и дарить подарки",
                       detail: "Новый год, Хэллоуин, День святого Валентина и день рождения питомца. Раз в день — подарок на клавиатуре.",
                       setting: .seasons, demo: .gift) {
                if let season = model.status.season { Note(text: season, symbol: "calendar") }
                if let gift = model.status.gift { Note(text: gift, symbol: "gift") }
            }
            ChipRow(title: "Примерить") {
                Button { model.play(.season(.winter)) } label: { Label("Новый год", systemImage: "snowflake") }
                Button { model.play(.season(.newYearNight)) } label: { Label("Салют", systemImage: "fireworks") }
                Button { model.play(.season(.halloween)) } label: { Label("Хэллоуин", systemImage: "moon.stars.fill") }
                Button { model.play(.season(.valentine)) } label: { Label("Валентин", systemImage: "heart.fill") }
                Button { model.play(.season(.birthday(years: 1))) } label: { Label("ДР", systemImage: "birthday.cake.fill") }
                    .help("День рождения")
            }
        }
    }
}

private struct IntegrationsTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Section("ИИ-агенты") {
            SettingRow(model: model, title: "Показывать статус агентов",
                       detail: "Облачко над головой: агент думает, ждёт вас или закончил.",
                       setting: .agents, demo: .agents)
            HStack {
                Button { model.run(.copyAgentPrompt) } label: {
                    Label("Подключить агента: скопировать промпт", systemImage: "doc.on.doc")
                }
                .buttonStyle(.pill(.accentColor, prominent: true))
                Spacer()
                if model.status.agentsShown {
                    Button { model.run(.clearAgents) } label: { Label("Убрать облачко", systemImage: "xmark") }
                        .buttonStyle(.pill(.secondary))
                }
            }
        }
        Section("Терминал") {
            SettingRow(model: model, title: "Реагировать на долгие команды",
                       detail: "Команда шла дольше 30 секунд: прошла — радуется, упала — сникает. Передаётся только имя команды.",
                       setting: .tasks, demo: .task)
            ChipRow(title: "Скопировать хук для", symbol: "doc.on.doc") {
                Button("zsh") { model.run(.copyHook("zsh")) }.buttonStyle(.pill(.accentColor, mono: true))
                Button("bash") { model.run(.copyHook("bash")) }.buttonStyle(.pill(.accentColor, mono: true))
                Button("fish") { model.run(.copyHook("fish")) }.buttonStyle(.pill(.accentColor, mono: true))
            }
        }
        Section("Календарь") {
            SettingRow(model: model, title: "Напоминать о встречах за 5 минут",
                       detail: "Табличка с названием встречи; клик открывает ссылку на звонок. Нужен доступ к календарю.",
                       setting: .calendar, demo: .meeting) {
                ForEach(model.status.calendar, id: \.self) { Note(text: $0) }
            }
        }
    }
}

private struct SystemTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if !model.status.keyboardAccess {
            Section {
                HStack(spacing: 12) {
                    IconTile(symbol: "exclamationmark.triangle.fill", tint: .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Питомец не видит нажатий клавиш")
                        Text("Нужен доступ к мониторингу ввода").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Разрешить…") { model.run(.grantAccess) }
                        .buttonStyle(.pill(.orange, prominent: true))
                }
            }
        }
        Section("Язык") {
            HStack(spacing: 12) {
                IconTile(symbol: "globe", tint: .indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Язык интерфейса")
                    if model.language.needsRelaunch {
                        Text("Язык сменится после перезапуска PetDesk").font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if model.language.needsRelaunch {
                    Button("Перезапустить") { AppLanguage.relaunch() }
                        .buttonStyle(.pill(.indigo, prominent: true))
                }
                Menu {
                    Picker("Язык интерфейса", selection: $model.language) {
                        Text(AppLanguage.system.title).tag(AppLanguage.system)
                        Divider()
                        ForEach(AppLanguage.available) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    Text(model.language.title).font(.system(size: 12, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.visible)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(.quaternary.opacity(0.6), in: Capsule())
            }
        }
        Section("На экране") {
            SettingRow(model: model, title: "Показывать питомца",
                       detail: "Выключите, чтобы спрятать питомца; PetDesk продолжит работать в строке меню.",
                       setting: .visible)
            SettingRow(model: model, title: "Не показывать в демонстрации экрана",
                       detail: "Вы видите питомца, а в демонстрации экрана и на скриншотах его нет.",
                       setting: .hideFromCapture)
            SettingRow(model: model, title: "Запускать при входе",
                       detail: "PetDesk откроется сам, когда вы войдёте в систему.",
                       setting: .login)
        }
        Section("Свои питомцы") {
            HStack(spacing: 12) {
                IconTile(symbol: "folder.fill", tint: .cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Папка с питомцами")
                    Text("Свои питомцы в формате pet.json").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.run(.openPetsFolder) } label: { Label("Открыть папку", systemImage: "folder") }
                    .buttonStyle(.pill)
            }
        }
    }
}
