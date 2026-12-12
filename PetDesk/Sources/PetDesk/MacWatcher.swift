import AppKit
import IOKit.ps

/// Things happening to the Mac itself: sleep and wake, screen lock, charger, battery, heat.
/// Everything here is allowed in the App Sandbox and needs no extra permission.
final class MacWatcher {
    struct Power: Equatable {
        var level: CGFloat      // 0...1
        var onAC: Bool
    }

    var onSleep: (() -> Void)?
    var onWake: (() -> Void)?
    var onPower: ((Power?) -> Void)?
    var onHot: ((Bool) -> Void)?

    private(set) var power: Power?
    private var powerSource: CFRunLoopSource?
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        observe(ws, NSWorkspace.willSleepNotification) { $0.onSleep?() }
        observe(ws, NSWorkspace.screensDidSleepNotification) { $0.onSleep?() }
        observe(ws, NSWorkspace.didWakeNotification) { $0.onWake?() }
        observe(ws, NSWorkspace.screensDidWakeNotification) { $0.onWake?() }

        let dist = DistributedNotificationCenter.default()
        observe(dist, Notification.Name("com.apple.screenIsLocked")) { $0.onSleep?() }
        observe(dist, Notification.Name("com.apple.screenIsUnlocked")) { $0.onWake?() }

        observe(NotificationCenter.default, ProcessInfo.thermalStateDidChangeNotification) { $0.reportHeat() }
        reportHeat()

        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            Unmanaged<MacWatcher>.fromOpaque(context).takeUnretainedValue().readPower()
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = source
        }
        readPower()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping (MacWatcher) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            if let self { action(self) }
        }
        tokens.append((center, token))
    }

    private func reportHeat() {
        let state = ProcessInfo.processInfo.thermalState
        onHot?(state == .serious || state == .critical)
    }

    private func readPower() {
        let next = Self.currentPower()
        guard next != power else { return }
        power = next
        onPower?(next)
    }

    /// Internal battery only; `nil` on Macs without one.
    static func currentPower() -> Power? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = d[kIOPSCurrentCapacityKey] as? Int,
                  let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let onAC = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            return Power(level: CGFloat(current) / CGFloat(max), onAC: onAC)
        }
        return nil
    }
}
