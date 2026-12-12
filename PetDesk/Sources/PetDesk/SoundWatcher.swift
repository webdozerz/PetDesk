import AppKit
import CoreAudio

/// Notices that the Mac is playing sound: some app sends audio to an output device.
/// Asks Core Audio only which processes are running output; never reads or records any audio.
final class SoundWatcher {
    var onChange: ((Bool) -> Void)?
    private(set) var playing = false
    /// Apps that keep output open without music (call apps are handled by call mode anyway).
    var ignoredBundles: Set<String> = [Bundle.main.bundleIdentifier ?? "", "com.apple.CoreSpeech", "com.apple.accessibility.heard"]

    private var timer: Timer?
    private var heardSince: Date?
    private var quietSince: Date?

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        heardSince = nil
        quietSince = nil
        if playing { playing = false; onChange?(false) }
    }

    private func poll() {
        let now = Date()
        let sound = !Self.playingApps().filter { !ignoredBundles.contains($0) }.isEmpty
        // A notification ding is not music: dance after 3 s of sound, stop after 3 s of quiet.
        if sound {
            quietSince = nil
            heardSince = heardSince ?? now
            if !playing, now.timeIntervalSince(heardSince!) >= 3 { set(true) }
        } else {
            heardSince = nil
            quietSince = quietSince ?? now
            if playing, now.timeIntervalSince(quietSince!) >= 3 { set(false) }
        }
    }

    private func set(_ value: Bool) {
        playing = value
        onChange?(value)
    }

    /// Bundle ids (or "pid N") of processes sending audio to an output device right now.
    static func playingApps() -> [String] {
        processObjects().compactMap { process -> String? in
            guard uint32(process, kAudioProcessPropertyIsRunningOutput) != 0 else { return nil }
            if let bundle = string(process, kAudioProcessPropertyBundleID), !bundle.isEmpty { return bundle }
            return "pid \(uint32(process, kAudioProcessPropertyPID))"
        }
    }

    private static func processObjects() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func uint32(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32 {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : 0
    }

    private static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }
}
