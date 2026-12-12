import AppKit
import SwiftUI

/// A point on an info card: an icon tile, a short title and a line or two of detail.
struct InfoPoint: Identifiable {
    let id = UUID()
    let symbol: String
    let tint: SwiftUI.Color
    let title: String
    let text: String
}

/// A command shown in a box with its own copy button.
struct InfoSnippet {
    let caption: String
    let code: String
}

/// What an info window says and which buttons it has.
struct InfoContent {
    enum Hero {
        /// The live pet waving hello.
        case pet(PreviewStageView)
        /// A big icon tile.
        case icon(String, SwiftUI.Color)
    }
    var hero: Hero
    var title: String
    var subtitle: String
    var points: [InfoPoint] = []
    var snippet: InfoSnippet?
    var primary: String = String(localized: "Готово")
    var secondary: String?
    /// The color of the primary button.
    var primaryTint: SwiftUI.Color = .accentColor
    /// The primary button cannot be undone: Return does not press it, it answers the secondary one.
    var destructive = false
}

/// A small window in the style of the settings, in place of a plain system alert.
/// The primary button calls `onPrimary`; the secondary one, or closing the window, calls `onSecondary`.
final class InfoWindowController: NSObject, NSWindowDelegate {
    private static var open: [InfoWindowController] = []

    private var window: NSWindow?
    private var onPrimary: (() -> Void)?
    private var onSecondary: (() -> Void)?
    private var answered = false

    @discardableResult
    static func show(_ content: InfoContent, onPrimary: (() -> Void)? = nil, onSecondary: (() -> Void)? = nil) -> InfoWindowController {
        let controller = InfoWindowController()
        controller.onPrimary = onPrimary
        controller.onSecondary = onSecondary
        controller.present(content)
        open.append(controller)
        return controller
    }

    private func present(_ content: InfoContent) {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = content.title
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: InfoCardView(
            content: content,
            primary: { [weak self] in self?.finish(primary: true) },
            secondary: { [weak self] in self?.finish(primary: false) }))
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func finish(primary: Bool) {
        guard !answered else { return }
        answered = true
        window?.close()
        if primary { onPrimary?() } else { onSecondary?() }
    }

    func windowWillClose(_ notification: Notification) {
        if !answered {
            answered = true
            onSecondary?()
        }
        Self.open.removeAll { $0 === self }
    }
}

private struct InfoCardView: View {
    let content: InfoContent
    let primary: () -> Void
    let secondary: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            hero
            VStack(spacing: 6) {
                Text(content.title)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(content.subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .padding(.top, 14)

            if !content.points.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(content.points) { point in
                        HStack(alignment: .top, spacing: 12) {
                            IconTile(symbol: point.symbol, tint: point.tint, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(point.title).font(.system(size: 13, weight: .semibold))
                                Text(point.text)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(16)
                .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 24)
                .padding(.top, 20)
            }

            if let snippet = content.snippet {
                SnippetBox(snippet: snippet)
                    .padding(.horizontal, 24)
                    .padding(.top, 12)
            }

            HStack(spacing: 10) {
                if let title = content.secondary {
                    Button(title, action: secondary)
                        .buttonStyle(.pill(.secondary))
                        .keyboardShortcut(content.destructive ? .defaultAction : .cancelAction)
                }
                if content.destructive {
                    Button(content.primary, action: primary)
                        .buttonStyle(.pill(content.primaryTint, prominent: true))
                } else {
                    Button(content.primary, action: primary)
                        .buttonStyle(.pill(content.primaryTint, prominent: true))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
            .padding(.top, 22)
            .padding(.bottom, 24)
        }
        .frame(width: 440)
        .focusEffectDisabled()
    }

    @ViewBuilder private var hero: some View {
        switch content.hero {
        case .pet(let stage):
            PreviewStage(view: stage)
                .frame(width: 220, height: 190)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [SwiftUI.Color.accentColor.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                )
        case .icon(let symbol, let tint):
            IconTile(symbol: symbol, tint: tint, size: 64)
                .shadow(color: tint.opacity(0.35), radius: 14, y: 6)
                .padding(.top, 14)
        }
    }
}

/// A command in a monospaced box, with a button that copies it.
private struct SnippetBox: View {
    let snippet: InfoSnippet
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snippet.caption)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Text(snippet.code)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(snippet.code, forType: .string)
                    withAnimation(.easeOut(duration: 0.15)) { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation(.easeOut(duration: 0.15)) { copied = false }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(.pill(copied ? .green : .accentColor))
                .help(copied ? String(localized: "Скопировано") : String(localized: "Скопировать"))
            }
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}
