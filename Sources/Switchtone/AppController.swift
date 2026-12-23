import AppKit
import Carbon.HIToolbox
import Darwin
import WidgetKit
import os

/// Owns the settings, the sound engine and the key listener, and turns what happens in the panel, the
/// windows, the shortcut, the actions and the system into state.
@MainActor
final class AppController {
    /// The running app's controller, for App Intents (they run in this process).
    static var shared: AppController?

    let model = AppModel()
    let settings = Settings()
    private let sound = SoundEngine()
    /// Where the Sounds folder lives (the app bundle).
    private let resources = Bundle.main.resourceURL
    private var listener: KeyListener!
    private var hearing: HearingCheck!
    private lazy var microphone = MicrophoneWatch { [weak self] on in self?.microphoneChanged(on) }
    private lazy var shortcut = Shortcut { [weak self] in self?.toggleFromAfar() }
    /// The trackpad tick, once the capability check has found an actuator. Read by the tap thread.
    private let tick = TickHolder()
    private let log = AppFacts.log("app")
    private var previewTask: Task<Void, Never>?
    /// Preview banks, decoded off the main thread and kept while the panel or a window is open.
    private var previewLoads: [Profile: Task<SoundBank?, Never>] = [:]
    /// Bumped by every profile choice; a decode that finishes after a newer choice is dropped.
    private var loadGeneration = 0
    /// Plays the new profile once it has loaded.
    private var auditionNext = false
    private var observers: [NSObjectProtocol] = []
    /// Watches the settings keys for writes from outside the app (`defaults write`, scripts).
    private var settingsObserver: DefaultsObserver?
    /// Looks for hidden keys while the panel or a window is open.
    private var surfaceTimer: Timer?
    private var openSurfaces: Set<Surface> = []

    /// Called when the menu bar icon should redraw.
    var onStateChange: (() -> Void)?
    /// Called when "Show menu bar icon" changes, from Settings or from outside the app.
    var onMenuBarIconChange: (() -> Void)?
    /// Shows where Input Monitoring is allowed.
    var onNeedsAccess: (() -> Void)?

    init() {
        let live = settings.live, sound = sound
        listener = KeyListener(
            gate: { live.gate },
            onStrike: { [tick] strike in
                // Ahead of the sound: the tick needs no audio cycle, and it costs this thread a flag.
                if strike.down, live.tickEnabled { tick.fire() }
                sound.play(strike, volume: live.volume)   // the gate already skips a silent volume
            },
            // A click inside a typing session means the next key is close: start the output now, so
            // it is ready by then. Free when it already runs (one atomic load); after a quiet spell
            // or in Low Power Mode a click does nothing, the first key restarts the output itself.
            onActivity: { if live.gate.enabled { sound.warmForClick() } },
            onRevoked: { [weak self] in
                // macOS switched the tap off; give it a moment, then see whether the permission is gone.
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(300))
                    self?.checkTap()
                }
            }
        )
        hearing = HearingCheck(heard: { [listener] in listener?.heard ?? 0 }, onHeard: { [weak self] in
            guard let self, self.model.hearing == .deaf else { return }
            self.setHearing(.hears)
        }, onDeaf: { [weak self] in self?.tapIsDeaf() })
        // The counters are written whenever the output pauses (and on a panel open and at quit), so
        // they can be read live without quitting Switchtone.
        sound.onPaused = { [weak self] reason in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.log.notice("output paused (\(reason, privacy: .public)): \(self.diagnostics, privacy: .public)")
            }
        }
        sound.onStatus = { [weak self] status in
            MainActor.assumeIsolated {
                guard let self, self.model.engine != status else { return }
                self.model.engine = status
                self.onStateChange?()
            }
        }
    }

    // MARK: Launch

    func launch() {
        Self.shared = self
        model.enabled = settings.enabled
        model.profile = settings.profile
        model.volume = settings.volume
        model.spatial = settings.spatial
        model.headTracking = settings.headTracking
        model.muteSecure = settings.muteSecure
        model.muteWithMicrophone = settings.muteWithMicrophone
        model.focusMuted = settings.focusMuted
        model.showMenuBarIcon = settings.showMenuBarIcon
        model.trackpadTick = settings.trackpadTick
        prepareTick()
        publishSharedState()
        settingsObserver = DefaultsObserver(defaults: settings.store, keys: Settings.watchedKeys) { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.settingsChangedOutside() } }
        }

        loadProfile(settings.profile)
        sound.configure(spatial: settings.spatial, headTracking: settings.headTracking)
        accessChanged()
        shortcut.register()
        if settings.muteWithMicrophone { microphone.start() }
        catchUpWithFocus()

        watchPresence()
    }

    // MARK: Someone at the Mac

    /// The display, the lock and the user at the Mac change on their own: a display can wake to a locked
    /// screen, and another user can be in front of an unlocked one. Keys come only with all three clear.
    private var asleep = false
    private var locked = false
    private var otherUser = false
    private var isHere: Bool { !asleep && !locked && !otherUser }

    private func watchPresence() {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        locked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false
        otherUser = !(session?[kCGSessionOnConsoleKey as String] as? Bool ?? true)

        let workspace = NSWorkspace.shared.notificationCenter
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ run: @escaping @MainActor (AppController) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { run(self) } }
            })
        }
        func presence(_ center: NotificationCenter, _ name: Notification.Name, _ state: ReferenceWritableKeyPath<AppController, Bool>, _ value: Bool) {
            observe(center, name) { me in
                let was = me.isHere
                me[keyPath: state] = value
                if me.isHere != was { me.presenceChanged() }
            }
        }
        presence(workspace, NSWorkspace.screensDidSleepNotification, \.asleep, true)
        presence(workspace, NSWorkspace.screensDidWakeNotification, \.asleep, false)
        presence(workspace, NSWorkspace.sessionDidResignActiveNotification, \.otherUser, true)
        presence(workspace, NSWorkspace.sessionDidBecomeActiveNotification, \.otherUser, false)
        presence(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked"), \.locked, true)
        presence(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsUnlocked"), \.locked, false)
        observe(workspace, NSWorkspace.didWakeNotification) { $0.checkTap(); $0.sound.recoverAfterWake() }
        observe(workspace, NSWorkspace.didActivateApplicationNotification) { if $0.isHere { $0.hearing.look() } }
    }

    /// Back at the Mac, the output starts now, so the first key finds it running instead of waking it. Away,
    /// it stops: no key can come.
    private func presenceChanged() {
        if isHere { hearing.resume() }
        runOutput()
    }

    /// The output runs only while a key could sound.
    private func runOutput() {
        if isHere, model.audible { sound.warmUp() } else { sound.stop() }
    }

    /// The defaults domain is the settings store (SPEC 6.5), so a write from outside the app, such as
    /// `defaults write` or a script, is adopted live: the panel, the sounds and the tap follow it, and
    /// `defaults read` never disagrees with what the app shows. The app's own writes arrive here too and
    /// change nothing, because the model already holds the value.
    private func settingsChangedOutside() {
        let repaired = settings.repair()
        if !repaired.isEmpty { log.notice("settings: restored \(repaired.sorted().joined(separator: ", "), privacy: .public)") }
        var adopted: [String] = []
        func adopt<Value: Equatable>(_ name: String, _ value: Value, _ path: ReferenceWritableKeyPath<AppModel, Value>, then run: () -> Void = {}) {
            guard model[keyPath: path] != value else { return }
            model[keyPath: path] = value
            adopted.append(name)
            run()
        }
        adopt("enabled", settings.enabled, \.enabled) { publishSharedState() }
        adopt("focusMuted", settings.focusMuted, \.focusMuted)
        adopt("volume", settings.volume, \.volume)
        adopt("muteWhenTypingPasswords", settings.muteSecure, \.muteSecure)
        adopt("muteWithMicrophone", settings.muteWithMicrophone, \.muteWithMicrophone) { followMicrophone() }
        adopt("trackpadTick", settings.trackpadTick, \.trackpadTick)
        adopt("profile", settings.profile, \.profile) { loadProfile(settings.profile) }
        adopt("spatial", settings.spatial, \.spatial) { sound.configure(spatial: settings.spatial, headTracking: settings.headTracking) }
        adopt("headTracking", settings.headTracking, \.headTracking) { sound.configure(spatial: settings.spatial, headTracking: settings.headTracking) }
        adopt("showMenuBarIcon", settings.showMenuBarIcon, \.showMenuBarIcon) { onMenuBarIconChange?() }
        guard !adopted.isEmpty else { return }
        log.notice("settings changed outside the app, adopted: \(adopted.joined(separator: ", "), privacy: .public)")
        audibilityChanged()
    }

    /// Anything that decides whether a key would sound has changed: the output runs exactly while it may.
    private func audibilityChanged() {
        runOutput()
        onStateChange?()
    }

    /// The capability check talks to the trackpad's driver, so it runs off the main thread. Without an
    /// actuator the feature is simply absent, and Settings says what it would need.
    private func prepareTick() {
        let holder = tick
        Task.detached(priority: .utility) { [weak self] in
            let actuator = MultitouchActuator.make()
            if let actuator { holder.install(TrackpadTick(actuator: actuator)) }
            let available = actuator != nil
            await MainActor.run {
                self?.model.tickAvailable = available
                self?.log.notice("trackpad tick: \(available ? "ready" : "no actuator", privacy: .public)")
            }
        }
    }

    /// Decodes the bank on a background task, then swaps it in on the main actor. The main thread never
    /// waits for the decode, so the selection's animation keeps its frames. The latest choice wins.
    private func loadProfile(_ profile: Profile) {
        loadGeneration &+= 1
        let generation = loadGeneration
        let resources = self.resources
        Task.detached(priority: .userInitiated) { [weak self] in
            // The decode's temporary files and buffers are autoreleased: drain
            // them, then give their pages back before the result goes to the main actor.
            let result = autoreleasepool { Result { () throws(SoundBank.LoadError) in try SoundBank.load(profile, from: resources) } }
            Self.returnFreedMemory()
            await self?.bankLoaded(result, profile: profile, generation: generation)
        }
    }

    private func bankLoaded(_ result: Result<SoundBank, SoundBank.LoadError>, profile: Profile, generation: Int) {
        guard generation == loadGeneration else { return }
        switch result {
        case .success(let bank):
            sound.setBank(bank)
            model.profileProblem = nil
            if auditionNext { play(profile, after: .zero) }
        case .failure(let error):
            model.profileProblem = error.message
            log.error("profile \(profile.rawValue, privacy: .public) failed to load")
        }
        auditionNext = false
        onStateChange?()
    }

    // MARK: Input Monitoring

    private var access: AccessItem? { AccessCenter.shared["inputMonitoring"] }
    /// At most one restart for a deaf tap in this time; a tap still deaf within it needs the user.
    private static let restartWindow: TimeInterval = 600

    /// The permission came or went. The access center watches it; this only follows.
    func accessChanged() {
        if access?.isAllowed ?? false {
            guard !listener.isRunning else { return }
            // A deaf tap that has just been allowed again: only a fresh process picks that up.
            if model.hearing == .deaf {
                settings.silentTapRelaunchAt = .now
                return Launch.restart()
            }
            guard listener.start() else { return tapIsDeaf() }
            log.notice("input monitoring: allowed, listening")
            setHearing(.hears)
            hearing.start()
        } else {
            hearing.stop()
            if listener.isRunning { log.notice("input monitoring: gone") }
            listener.stop()
            // Asked again after a deaf tap, the state stays until the answer is there.
            if model.hearing != .deaf { setHearing(.notAllowed) }
        }
    }

    private func setHearing(_ state: AppModel.Hearing) {
        guard model.hearing != state else { return }
        model.hearing = state
        audibilityChanged()
    }

    /// macOS allows Switchtone and still keeps every key from it. A fresh process usually cures that. When
    /// it does not, the permission belongs to an older copy, and only allowing it again helps.
    private func tapIsDeaf() {
        if let last = settings.silentTapRelaunchAt, abs(last.timeIntervalSinceNow) < Self.restartWindow {
            log.notice("keys are typed and none arrive, after a restart too: the permission is an older copy's")
            setHearing(.deaf)
            return
        }
        log.notice("keys are typed and none arrive; restarting once")
        settings.silentTapRelaunchAt = .now
        Launch.restart()
    }

    /// A tap macOS has switched off is started again, or given up when the permission is gone.
    func checkTap() {
        AccessCenter.shared.refresh()
        guard listener.isRunning, !listener.isHealthy else { return }
        listener.stop()
        accessChanged()
    }

    /// The button for a missing permission: the window with the steps, and the question itself.
    func requestAccess() {
        onNeedsAccess?()
        if let access { AccessCenter.shared.request(access) }
    }

    // MARK: Actions

    func setEnabled(_ on: Bool) {
        settings.enabled = on
        model.enabled = on
        log.notice("sounds \(on ? "on" : "off", privacy: .public)")
        publishSharedState()
        audibilityChanged()
    }

    /// The shortcut and Option-click, with nothing of Switchtone's on screen. Turning the sounds on without the
    /// permission shows what is missing.
    func toggleFromAfar() {
        setEnabled(!model.enabled)
        Haptics.perform(.generic)
        if model.enabled, model.hearing != .hears { onNeedsAccess?() }
    }

    /// `audition` plays the new switch once: for a choice made with the keyboard, which no hover came before.
    func choose(_ profile: Profile, audition: Bool = false) {
        guard profile != model.profile else { return }
        if audition { stopPreview() }
        settings.profile = profile
        model.profile = profile
        auditionNext = audition
        Haptics.perform(.generic)
        loadProfile(profile)
        onStateChange?()
    }

    /// `final` is true when the slider is released: then the new level plays once.
    func setVolume(_ value: Float, final: Bool) {
        let old = model.volume, wasMuted = model.volumeMuted
        if value != old {
            settings.volume = value
            model.volume = settings.volume
            // A detent at the ends of the scale, as the system volume slider has.
            if (old > 0 && model.volume <= 0) || (old < 1 && model.volume >= 1) { Haptics.perform(.levelChange) }
            // At silence nothing plays, so the output is let go; the first step above it brings it back
            // before the next key.
            if model.volumeMuted != wasMuted { audibilityChanged() }
        }
        if final, model.mayPlay {
            sound.preview([Strike(keyClass: .key, down: true, keyCode: 5, intensity: 0.6)], volume: model.volume)
        }
    }

    func setSpatial(_ on: Bool) {
        settings.spatial = on
        model.spatial = on
        sound.configure(spatial: on, headTracking: settings.headTracking)
        if model.mayPlay { sound.preview(Self.phrase(spread: true), volume: model.volume) }
    }

    func setHeadTracking(_ on: Bool) {
        settings.headTracking = on
        model.headTracking = on
        sound.configure(spatial: settings.spatial, headTracking: on)
    }

    func setTrackpadTick(_ on: Bool) {
        settings.trackpadTick = on
        model.trackpadTick = on
        if on { tick.fire() }
    }

    func setMuteSecure(_ on: Bool) {
        settings.muteSecure = on
        model.muteSecure = on
    }

    func setMuteWithMicrophone(_ on: Bool) {
        settings.muteWithMicrophone = on
        model.muteWithMicrophone = on
        followMicrophone()
    }

    private func followMicrophone() {
        if model.muteWithMicrophone { microphone.start() } else { microphone.stop() }
    }

    private func microphoneChanged(_ on: Bool) {
        let on = on && model.muteWithMicrophone
        guard on != model.microphoneOn else { return }
        settings.live.set(microphoneOn: on)
        model.microphoneOn = on
        log.notice("microphone \(on ? "in use, muted" : "free again", privacy: .public)")
        audibilityChanged()
    }

    func setFocusMuted(_ muted: Bool) {
        guard muted != model.focusMuted else { return }
        settings.focusMuted = muted
        model.focusMuted = muted
        log.notice("focus filter: \(muted ? "muted" : "not muted", privacy: .public)")
        audibilityChanged()
    }

    /// A Focus can end while Switchtone is not running, and nobody would lift the mute then.
    private func catchUpWithFocus() {
        guard model.focusMuted else { return }
        Task { @MainActor [weak self] in
            do {
                self?.setFocusMuted(try await SwitchtoneFocusFilter.current.mute ?? false)
            } catch {
                // No filter of Switchtone's is active, or macOS does not run it for this build.
                self?.setFocusMuted(false)
            }
        }
    }

    /// Settings > General > Show menu bar icon. Everything stays reachable from Settings either way.
    func setShowMenuBarIcon(_ on: Bool) {
        settings.showMenuBarIcon = on
        model.showMenuBarIcon = on
        log.notice("menu bar icon \(on ? "shown" : "hidden", privacy: .public)")
        onMenuBarIconChange?()
    }

    /// Tells the Control Center control whether the sounds are on.
    private func publishSharedState() {
        guard SharedState.writeEnabled(settings.enabled) else {
            log.error("could not write the shared state for the control")
            return
        }
        ControlCenter.shared.reloadControls(ofKind: SharedState.controlKind)
    }

    /// On quit: the control shows off until the next launch says otherwise.
    func publishNotRunning() {
        SharedState.writeEnabled(false)
        ControlCenter.shared.reloadControls(ofKind: SharedState.controlKind)
    }

    // MARK: The panel and the windows

    enum Surface { case panel, window }

    /// The panel or a window opened or closed. While one is open, the sounds to try are at hand and hidden
    /// keys are noticed; with both closed neither costs anything.
    func surface(_ surface: Surface, isOpen: Bool) {
        if isOpen { openSurfaces.insert(surface) } else { openSurfaces.remove(surface) }
        if !isOpen { stopPreview() }
        if openSurfaces.isEmpty {
            surfaceTimer?.invalidate()
            surfaceTimer = nil
            model.keysHidden = false
            if !previewLoads.isEmpty {
                previewLoads.removeAll()
                Self.returnFreedMemory()
            }
            return
        }
        guard isOpen else { return }
        log.notice("opened: \(self.diagnostics, privacy: .public)")
        checkTap()
        runOutput()
        // The other two profiles are decoded now, in the background, so the first hover over a card plays at
        // once and costs the main thread nothing.
        for profile in Profile.allCases where profile != model.profile { _ = previewLoad(profile) }
        guard surfaceTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let hidden = IsSecureEventInputEnabled()
                if hidden != self.model.keysHidden { self.model.keysHidden = hidden }
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        surfaceTimer = timer
    }

    /// The preview bank for a profile, decoded once off the main thread. Nil when its sounds cannot be read.
    private func previewLoad(_ profile: Profile) -> Task<SoundBank?, Never> {
        if let existing = previewLoads[profile] { return existing }
        let resources = self.resources
        let task = Task.detached(priority: .utility) {
            autoreleasepool { try? SoundBank.load(profile, from: resources) }
        }
        previewLoads[profile] = task
        return task
    }

    /// Resting the pointer on a card plays a short phrase in that switch. Sweeping across the cards stays quiet.
    func startPreview(_ profile: Profile) { play(profile, after: .milliseconds(280)) }

    private func play(_ profile: Profile, after wait: Duration) {
        previewTask?.cancel()
        previewTask = Task { @MainActor [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard let self, !Task.isCancelled, self.model.mayPlay else { return }
            var bank: SoundBank?
            if profile != self.sound.bankProfile {
                // Usually ready already; never decoded on this thread.
                bank = await self.previewLoad(profile).value
                guard bank != nil, !Task.isCancelled, self.model.mayPlay else { return }
            }
            self.model.previewing = profile
            self.sound.preview(Self.phrase(spread: false), volume: self.model.volume, bank: bank)
            try? await Task.sleep(for: .milliseconds(900))
            if !Task.isCancelled, self.model.previewing == profile { self.model.previewing = nil }
        }
    }

    func stopPreview() {
        previewTask?.cancel()
        previewTask = nil
        if model.previewing != nil {
            model.previewing = nil
            sound.silence()
        }
    }

    /// One key of the keyboard drawn in Settings, pressed or let go with the pointer.
    func strike(_ keyCode: Int64, down: Bool) {
        guard model.mayPlay else { return }
        if down, model.trackpadTick { tick.fire() }
        sound.preview([Strike(keyClass: KeyClass(keyCode: keyCode), down: down, keyCode: keyCode, intensity: 0.2)], volume: model.volume)
    }

    /// "hello" and a space, typed at an easy pace. `spread` walks it from the
    /// left of the keyboard to the right so the 3D width is heard.
    private nonisolated static func phrase(spread: Bool) -> [Strike] {
        let keys: [Int64] = spread ? [50, 13, 3, 38, 31, 51] : [4, 14, 37, 37, 31, 49]
        let downs: [Double] = [0, 0.12, 0.22, 0.35, 0.45, 0.62]
        var strikes: [Strike] = []
        for (i, key) in keys.enumerated() {
            let cls = KeyClass(keyCode: key)
            strikes.append(Strike(keyClass: cls, down: true, keyCode: key, intensity: 0.6, delay: downs[i]))
            strikes.append(Strike(keyClass: cls, down: false, keyCode: key, intensity: 0.6, delay: downs[i] + 0.075))
        }
        return strikes
    }

    /// Decoding a bank goes through large temporary arrays; give their pages
    /// back to the system instead of keeping them as empty malloc regions.
    private nonisolated static func returnFreedMemory() {
        malloc_zone_pressure_relief(nil, 0)
    }

    // MARK: Diagnostics

    /// Writes the counters to the log now (the app does this on a `SIGUSR1`, so they can be read live).
    func logDiagnostics() {
        log.notice("counters: \(self.diagnostics, privacy: .public)")
    }

    var diagnostics: String {
        let keys = listener.counters, audio = sound.counters
        return "tick \(tick.count), received \(keys.received), played \(keys.played), repeat \(keys.skippedRepeat), secure \(keys.skippedSecure), "
            + "off \(keys.skippedDisabled), orphan releases \(keys.skippedOrphanRelease), tap delay median \(keys.tapDelayMedian) µs "
            + "p95 \(keys.tapDelayP95) µs avg \(keys.tapDelayAverage) µs max \(keys.tapDelayMax) µs, first key after quiet avg "
            + "\(keys.tapDelayAfterQuiet) µs (\(keys.afterQuietCount)); scheduled \(audio.scheduled), woke+played \(audio.playedWhileWaking), "
            + "woke+dropped \(audio.droppedWhileWaking), woke+lost \(audio.lostWhileWaking), refused \(audio.refused)"
    }
}
