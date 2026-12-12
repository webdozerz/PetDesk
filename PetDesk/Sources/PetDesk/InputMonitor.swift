import AppKit
import Carbon.HIToolbox

/// Listens to key and mouse presses system-wide with a listen-only event tap
/// (needs the Input Monitoring permission, which sandboxed apps may use).
///
/// Privacy: only *that* a key was pressed and on which half of the keyboard is used.
/// Key codes are never stored, logged or sent anywhere.
final class InputMonitor {
    var onKey: ((_ leftHand: Bool) -> Void)?
    var onClick: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    var isRunning: Bool { tap != nil }

    static var hasAccess: Bool { CGPreflightListenEventAccess() }

    /// Shows the system prompt the first time; afterwards the user has to use System Settings.
    @discardableResult
    static func requestAccess() -> Bool { CGRequestListenEventAccess() }

    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                          options: .listenOnly, eventsOfInterest: mask,
                                          callback: inputTapCallback, userInfo: refcon) else {
            return false
        }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        return true
    }

    fileprivate func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .keyDown:
            guard event.getIntegerValueField(.keyboardEventAutorepeat) == 0 else { return }
            let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
            onKey?(Self.leftHandKeys.contains(code))
        case .leftMouseDown, .rightMouseDown:
            onClick?()
        default:
            break
        }
    }

    /// Keys typed with the left hand on a standard layout (decides which paw moves).
    private static let leftHandKeys: Set<Int> = [
        kVK_ANSI_Grave, kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
        kVK_Tab, kVK_ANSI_Q, kVK_ANSI_W, kVK_ANSI_E, kVK_ANSI_R, kVK_ANSI_T,
        kVK_CapsLock, kVK_ANSI_A, kVK_ANSI_S, kVK_ANSI_D, kVK_ANSI_F, kVK_ANSI_G,
        kVK_Shift, kVK_ANSI_Z, kVK_ANSI_X, kVK_ANSI_C, kVK_ANSI_V, kVK_ANSI_B,
        kVK_Escape, kVK_Control, kVK_Option, kVK_Command, kVK_Function,
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
    ]
}

private func inputTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
                              refcon: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    if let refcon {
        Unmanaged<InputMonitor>.fromOpaque(refcon).takeUnretainedValue().handle(type, event)
    }
    return Unmanaged.passUnretained(event)
}

/// Polls macOS "Secure Event Input": it is on while a password field has focus
/// (and macOS then stops delivering key presses to other apps anyway).
final class PasswordWatcher {
    var onChange: ((Bool) -> Void)?
    private(set) var isActive = false
    private var clearStreak = 0
    private var timer: Timer?

    func start() {
        let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let secure = IsSecureEventInputEnabled()
        if secure {
            clearStreak = 0
            if !isActive { isActive = true; onChange?(true) }
        } else if isActive {
            // Wait two ticks (~0.3 s) before opening the eyes, so focus jumping inside a login form doesn't flicker.
            clearStreak += 1
            if clearStreak >= 2 { isActive = false; clearStreak = 0; onChange?(false) }
        }
    }
}
