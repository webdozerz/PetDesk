import CoreAudio
import CoreMediaIO
import Foundation

/// Notices a video call: some app is using a microphone or a camera.
/// It asks the system only whether a device is busy; it never opens a device or reads audio or video,
/// so it needs neither microphone nor camera access.
final class CallWatcher {
    struct Status: Equatable {
        var microphone = false
        var camera = false
        var active: Bool { microphone || camera }
    }

    var onChange: ((Status) -> Void)?
    private(set) var status = Status()
    private var timer: Timer?
    private var calmSince: Date?

    /// Polls once a second: two property reads, cheap enough.
    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        calmSince = nil
        if status.active {
            status = Status()
            onChange?(status)
        }
    }

    private func poll() {
        let next = Status(microphone: Self.microphoneInUse(), camera: Self.cameraInUse())
        // Short gaps (an app reopening the device) must not flicker the pet: the call ends after 2 calm seconds.
        // Muting in a call app usually keeps the device running, so it does not end the call.
        if status.active && !next.active {
            let since = calmSince ?? Date()
            calmSince = since
            guard Date().timeIntervalSince(since) >= 2 else { return }
        } else {
            calmSince = nil
        }
        guard next != status else { return }
        status = next
        onChange?(next)
    }

    // MARK: - Microphone (CoreAudio)

    /// Input-capable audio devices and cameras the system lets the app see (for `--call-status`).
    static func deviceCounts() -> (microphones: Int, cameras: Int) {
        (audioDevices().filter(hasInput).count, cameraDevices().count)
    }

    static func microphoneInUse() -> Bool {
        audioDevices().contains { hasInput($0) && isRunningSomewhere($0) }
    }

    private static func audioDevices() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func hasInput(_ device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams,
                                                 mScope: kAudioObjectPropertyScopeInput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func isRunningSomewhere(_ device: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var running: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr && running != 0
    }

    // MARK: - Camera (CoreMediaIO)

    static func cameraInUse() -> Bool {
        cameraDevices().contains { device in
            var running = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                                                    mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                                                    mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
            var value: UInt32 = 0
            var got: UInt32 = 0
            return CMIOObjectGetPropertyData(device, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &value) == noErr
                && value != 0
        }
    }

    private static func cameraDevices() -> [CMIOObjectID] {
        var address = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
                                                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &ids) == noErr else { return [] }
        return ids
    }
}
