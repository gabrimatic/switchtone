import Foundation
import Observation

/// What the panel and the windows show, as plain state.
@MainActor @Observable
final class AppModel {
    enum Hearing: Equatable {
        /// The tap runs and keys arrive.
        case hears
        /// Input Monitoring is not allowed.
        case notAllowed
        /// Allowed, and still no key arrives: macOS holds the permission for an older copy.
        case deaf
    }

    var enabled = true
    var profile: Profile = .tactile
    var volume: Float = 0.6
    var spatial = true
    var headTracking = true
    var muteSecure = true
    var focusMuted = false
    /// "Mute while the microphone is on".
    var muteWithMicrophone = false
    /// An app is using a microphone. Only read while the setting above is on.
    var microphoneOn = false
    /// The menu bar icon is shown. With it off everything stays reachable from Settings.
    var showMenuBarIcon = true
    /// A trackpad tick with each key press.
    var trackpadTick = true
    /// This Mac has a trackpad actuator Switchtone can use.
    var tickAvailable = true
    var hearing: Hearing = .hears
    /// Secure keyboard entry is on in another app, so macOS hides every key. Only read while the panel or a
    /// window is open.
    var keysHidden = false
    var engine = EngineStatus()
    var profileProblem: String?
    /// The profile whose card is playing its preview.
    var previewing: Profile?

    /// Below this the volume is silence: strikes are skipped and the output stays asleep.
    nonisolated static let silentVolume: Float = 0.001

    var volumeMuted: Bool { volume <= Self.silentVolume }

    /// Nothing the user chose keeps Switchtone quiet. Previews play then, with or without the permission.
    var mayPlay: Bool { enabled && !focusMuted && !microphoneOn && !volumeMuted }

    /// A key would sound: `mayPlay`, and the keys are heard.
    var audible: Bool { mayPlay && hearing == .hears }

    /// Audible and nothing in the way.
    var sounding: Bool { audible && blocker == nil }

    // MARK: What is in the way

    /// The one thing in the way, most fundamental first. The panel and Settings show only this one, so two
    /// notices never explain the same silence.
    enum Blocker: Equatable {
        case notAllowed, deaf
        /// macOS has no output to play on.
        case noOutput
        /// The chosen switch's sounds could not be read.
        case noSounds(String)
        case focus, microphone
        case macMuted, keysHidden
    }

    var blocker: Blocker? {
        switch hearing {
        case .notAllowed: return .notAllowed
        case .deaf: return .deaf
        case .hears: break
        }
        guard enabled else { return nil }
        if engine.noOutput { return .noOutput }
        if let profileProblem { return .noSounds(profileProblem) }
        if focusMuted { return .focus }
        if microphoneOn { return .microphone }
        if volumeMuted { return nil }
        if engine.systemMuted { return .macMuted }
        if keysHidden { return .keysHidden }
        return nil
    }

    /// Only the user can clear it, so the menu bar icon shows it.
    var needsAttention: Bool {
        switch blocker {
        case .notAllowed, .deaf, .noOutput, .noSounds: true
        default: false
        }
    }

    /// The state in a few words, the same in the panel, in Settings and on the menu bar icon.
    var stateLine: String {
        switch blocker {
        case .notAllowed, .deaf: "Needs your permission"
        case .noOutput, .noSounds: "No sound"
        case .focus: "Paused by Focus"
        case .microphone: "Paused by the microphone"
        // Switchtone itself is on; the notice says the rest.
        case .macMuted, .keysHidden, nil:
            if !enabled { "Off" } else if volumeMuted { "On, at volume 0" } else { "On · \(profile.title)" }
        }
    }

    // MARK: The output

    var onHeadphones: Bool { engine.route.kind == .headphones }

    /// Where the sound goes, in the panel.
    var routeLine: String {
        guard spatial else { return "Plain stereo" }
        return engine.route.kind == .none ? "No output" : engine.route.name
    }

    /// The same for Settings, with what it does.
    var spatialLine: String {
        guard spatial else { return "Off: plain stereo, with every key close to the middle." }
        return switch engine.route.kind {
        case .none: "Each key sounds from its own place."
        case .headphones: "Each key sounds from its own place around your head, on \(engine.route.name)."
        case .builtInSpeakers, .externalSpeakers: "Each key sounds from its own place, left to right, on \(engine.route.name)."
        }
    }

    var routeSymbol: String {
        guard spatial else { return "speaker.wave.2" }
        switch engine.route.kind {
        case .headphones:
            let name = engine.route.name.lowercased()
            if name.contains("airpods max") { return "airpodsmax" }
            if name.contains("airpods pro") { return "airpodspro" }
            if name.contains("airpods") { return "airpods" }
            return "headphones"
        case .builtInSpeakers: return "laptopcomputer"
        case .externalSpeakers: return "hifispeaker"
        case .none: return "speaker.wave.2"
        }
    }
}
