import AppKit

if let i = CommandLine.arguments.firstIndex(of: "--preview"), i + 1 < CommandLine.arguments.count {
    PreviewRenderer.render(to: CommandLine.arguments[i + 1])
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--preview-effects"), i + 1 < CommandLine.arguments.count {
    let pet = i + 2 < CommandLine.arguments.count ? CommandLine.arguments[i + 2] : nil
    PreviewRenderer.renderEffects(to: CommandLine.arguments[i + 1], petId: pet)
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--preview-stages"), i + 1 < CommandLine.arguments.count {
    PreviewRenderer.renderStages(to: CommandLine.arguments[i + 1])
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--preview-menu"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { MenuHeaderView.renderPreview(to: CommandLine.arguments[i + 1]) }
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--export-icon"), i + 1 < CommandLine.arguments.count {
    PreviewRenderer.renderIcon(to: CommandLine.arguments[i + 1])
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--export-dmg-background"), i + 1 < CommandLine.arguments.count {
    PreviewRenderer.renderDMGBackground(to: CommandLine.arguments[i + 1])
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--demo-gif"), i + 1 < CommandLine.arguments.count {
    let pet = i + 2 < CommandLine.arguments.count ? CommandLine.arguments[i + 2] : nil
    PreviewRenderer.renderDemo(to: CommandLine.arguments[i + 1], petId: pet)
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--social-preview"), i + 1 < CommandLine.arguments.count {
    PreviewRenderer.renderSocialPreview(to: CommandLine.arguments[i + 1])
    exit(0)
}
if CommandLine.arguments.contains("--agent-prompt") {
    print(AgentSetup.prompt)
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--terminal-hook") {
    let shell = i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : "zsh"
    print(shell == "fish" ? TerminalHook.fish : shell == "bash" ? TerminalHook.bash : TerminalHook.zsh)
    exit(0)
}
if CommandLine.arguments.contains("--life-status") {
    for (key, value) in UserDefaults.standard.dictionaryRepresentation() where key.hasPrefix("life.") {
        guard let data = value as? Data, let life = try? JSONDecoder().decode(PetLife.self, from: data) else { continue }
        print(String(format: "%@: %@%@, %d keys, %d taps, mood %.0f%%, energy %.0f%%, no break %d min", key, life.stage.title,
                     life.form.map { " (\($0.title))" } ?? "", life.keystrokes, life.taps, life.mood * 100, life.energy * 100, Int(life.workStreak / 60)))
    }
    exit(0)
}
if CommandLine.arguments.contains("--sound-status") {
    let apps = SoundWatcher.playingApps()
    print(apps.isEmpty ? "no app is playing sound" : "playing: " + apps.joined(separator: ", "))
    exit(0)
}
if CommandLine.arguments.contains("--call-status") {
    let devices = CallWatcher.deviceCounts()
    print("microphones: \(devices.microphones), in use: \(CallWatcher.microphoneInUse())")
    print("cameras: \(devices.cameras), in use: \(CallWatcher.cameraInUse())")
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--export-sprites"), i + 1 < CommandLine.arguments.count {
    PreviewRenderer.exportSprites(to: CommandLine.arguments[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
