import AppKit
import Carbon.HIToolbox
import CoreGraphics

/// Makes sure a tap macOS accepted really hears keys.
///
/// macOS can hand out a tap that stays deaf: the permission is there, and it belongs to an older copy of the
/// app. So until the first key arrives, this compares two facts: the system's own clock of the last key press
/// anywhere, and what the tap has heard. Keys typed twice over with nothing heard mean a deaf tap. One heard
/// key ends the check for good. It looks every few seconds for the first two minutes, and after that only
/// when the user switches apps or comes back to the Mac.
@MainActor
final class HearingCheck {
    private static let interval: TimeInterval = 3
    private static let watchSeconds: TimeInterval = 120

    private let heard: () -> Int
    private let onHeard: () -> Void
    private let onDeaf: () -> Void
    private var timer: Timer?
    private var began: Date?
    private var heardBefore = 0
    private var lastLook = Date.distantPast
    private var missed = 0
    private var toldOfSecureInput = false

    init(heard: @escaping () -> Int, onHeard: @escaping () -> Void, onDeaf: @escaping () -> Void) {
        self.heard = heard
        self.onHeard = onHeard
        self.onDeaf = onDeaf
    }

    func start() {
        stop()
        began = .now
        lastLook = .now
        heardBefore = heard()
        missed = 0
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let began = self.began else { return }
                self.look()
                if Date.now.timeIntervalSince(began) > Self.watchSeconds { self.timer?.invalidate() }
            }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        began = nil
    }

    /// Back from a locked screen or another user: the keys typed there were never this app's to hear.
    func resume() {
        lastLook = .now
        missed = 0
    }

    /// Does nothing once a key has been heard.
    func look() {
        guard began != nil else { return }
        if heard() > heardBefore {
            stop()
            onHeard()
            return
        }
        let sinceLook = Date.now.timeIntervalSince(lastLook)
        let sinceKey = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown)
        // A key pressed since the last look, and long enough ago to have arrived.
        guard sinceLook > 1, sinceKey > 0.05, sinceKey < sinceLook else { return }
        lastLook = .now
        // While secure keyboard entry is on macOS hides every key from every tap.
        guard !IsSecureEventInputEnabled() else {
            if !toldOfSecureInput { AppFacts.log("keys").notice("secure keyboard entry is on; macOS hides keys from every app until it ends") }
            toldOfSecureInput = true
            return
        }
        missed += 1
        // Once can be a password field that has just closed.
        if missed >= 2 { missed = 0; onDeaf() }
    }
}
