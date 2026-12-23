import CoreAudio
import Foundation

/// Whether any app is using a microphone, for "Mute while the microphone is on".
///
/// Core Audio lists every process that uses sound and says for each whether it is recording. This reads
/// only that. It needs no permission, opens no microphone, and learns nothing of what is recorded. It
/// waits for Core Audio's own notifications, so nothing runs in between.
final class MicrophoneWatch: @unchecked Sendable {
    private let queue = DispatchQueue(label: "info.gabrimatic.switchtone.microphone", qos: .utility)
    private let onChange: @MainActor @Sendable (Bool) -> Void
    // Touched only on `queue`.
    private var listListener: AudioListener?
    private var processes: [AudioObjectID: [AudioListener]] = [:]
    private var inUse = false

    init(onChange: @escaping @MainActor @Sendable (Bool) -> Void) { self.onChange = onChange }

    func start() {
        queue.async { [self] in
            guard listListener == nil else { return }
            listListener = AudioListener(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList, queue: queue) { [weak self] in
                self?.follow()
            }
            follow()
        }
    }

    func stop() {
        queue.async { [self] in
            listListener = nil
            processes.removeAll()
            report(false)
        }
    }

    /// Watches the processes there are now.
    private func follow() {
        guard listListener != nil else { return }
        let now = Set(Self.processList())
        for gone in processes.keys where !now.contains(gone) { processes[gone] = nil }
        for process in now where processes[process] == nil {
            // Core Audio announces no change of "is recording" itself. It does announce when a process starts or
            // stops, and when the devices it records from change, and between them they cover it.
            let started = AudioListener(process, kAudioProcessPropertyIsRunning, queue: queue) { [weak self] in self?.settle() }
            let devices = AudioListener(process, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput, queue: queue) { [weak self] in
                self?.settle()
            }
            processes[process] = [started, devices].compactMap { $0 }
        }
        settle()
    }

    /// Reads now, and once more when the change has landed.
    private func settle() {
        read()
        queue.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.read() }
    }

    private func read() {
        guard listListener != nil else { return }
        report(processes.keys.contains { process in
            let recording: UInt32? = AudioRoute.property(process, kAudioProcessPropertyIsRunningInput)
            return recording == 1 && !Self.listensForItsName(process)
        })
    }

    private func report(_ value: Bool) {
        guard value != inUse else { return }
        inUse = value
        DispatchQueue.main.async { [onChange] in MainActor.assumeIsolated { onChange(value) } }
    }

    /// The system's own wake-word listeners keep a microphone open around the clock. Nobody is on a call.
    private static func listensForItsName(_ process: AudioObjectID) -> Bool {
        guard let id = AudioRoute.string(process, kAudioProcessPropertyBundleID) else { return false }
        return id.lowercased().hasPrefix("com.apple.corespeech") || id == "com.apple.accessibility.heard"
    }

    private static func processList() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &list) == noErr else { return [] }
        return Array(list.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }
}
