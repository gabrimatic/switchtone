import AppKit
import SwiftUI

/// The menu bar icon with its panel, and what the shared windows and menus say about Switchtone.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = AppFacts.log("app")
    private let controller = AppController()
    private var panel: PanelController?
    private var diagnosticsSignal: DispatchSourceSignal?
    private var launched = false

    private var model: AppModel { controller.model }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Relocate.offerIfNeeded() { return }
        launched = true
        Shell.start(self, access: [
            .inputMonitoring("To hear when a key goes down and up. Never what you type, and nothing is kept."),
        ])
        controller.onStateChange = { [weak self] in self?.updateIcon() }
        controller.onMenuBarIconChange = { [weak self] in self?.applyMenuBarIcon() }
        controller.onNeedsAccess = { [weak self] in self?.showAccess() }
        AccessCenter.shared.onChange = { [weak self] in self?.controller.accessChanged() }
        AppWindows.shared.onChange = { [weak self] open in self?.controller.surface(.window, isOpen: open) }
        controller.launch()
        // Only after the settings are read: with "Show menu bar icon" off the item is never created, so it
        // never takes room in a crowded menu bar, not even for a moment.
        applyMenuBarIcon()
        Shell.showAtLaunch()

        // SIGUSR1 writes the key counters to the log (no timer, nothing runs until the signal comes).
        signal(SIGUSR1, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.controller.logDiagnostics() } }
        source.resume()
        diagnosticsSignal = source
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel?.close()
        Shell.reopen()
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        guard launched else { return }
        log.info("quitting: \(self.controller.diagnostics, privacy: .public)")
        // Not running: the Control Center switch must not keep claiming the sounds are on.
        controller.publishNotRunning()
    }

    /// Where the permission is allowed: the welcome window until it is finished, Settings after that.
    private func showAccess() {
        panel?.close()
        if onboardingDone { SettingsWindow.shared.show(page: SettingsPage.permissionsID) } else { WelcomeWindow.shared.show() }
    }

    // MARK: Menu bar icon

    /// Shows or removes the icon to match "Show menu bar icon". Everything it offers is also in Settings.
    private func applyMenuBarIcon() {
        if model.showMenuBarIcon {
            guard panel == nil else { return }
            panel = PanelController(controller: controller)
            updateIcon()
        } else {
            panel?.remove()
            panel = nil
            log.info("menu bar icon: off in Settings")
        }
    }

    private func updateIcon() {
        guard let button = panel?.button else { return }
        let state: StatusIcon.State = model.needsAttention ? .attention : (model.audible ? .sounding : .quiet)
        button.image = StatusIcon.image(state)
        button.appearsDisabled = state == .quiet
        button.toolTip = "Switchtone: \(model.stateLine)"
        button.setAccessibilityLabel("Switchtone")
        button.setAccessibilityValue(model.stateLine)
    }

    /// The Dock icon shows while a window is open, and offers the same switch.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(ActionItem("Pause Switchtone", on: !model.enabled) { [controller] in controller.setEnabled(!controller.model.enabled) })
        return menu
    }
}

extension AppDelegate: ShellHost {
    var tagline: String { "Mechanical keyboard sounds for every key you press, in 3D." }
    var welcomeLine: String { "Every key you press sounds like a mechanical keyboard, from the place where it sits." }
    var welcomeScene: AnyView { AnyView(KeyboardScene()) }
    var onboardingDone: Bool {
        get { controller.settings.onboardingCompleted }
        set { controller.settings.onboardingCompleted = newValue }
    }
    var pause: PauseSwitch? {
        PauseSwitch(isOn: { [model] in !model.enabled }, toggle: { [controller] in controller.setEnabled(!controller.model.enabled) })
    }

    var tips: [Tip] {
        [Tip(what: "Open the panel", how: "Click the menu bar icon"),
         Tip(what: "Sounds on or off", how: "\(Shortcut.display) in any app, or Option-click the icon"),
         Tip(what: "Hear a switch", how: "Rest the pointer on its card"),
         Tip(what: "Switch and volume by key", how: "1, 2, 3 and ↑ ↓ in the open panel"),
         Tip(what: "Hear where a key sits", how: "Click the keyboard in Settings > Sounds")]
    }

    var pages: [SettingsPage] {
        let controller = controller
        return [SettingsPage("sounds", "Sounds", symbol: "keyboard", isOn: { controller.model.enabled }) { SoundsPane(controller: controller) },
                SettingsPage("general", "General", symbol: "gearshape", section: "") { GeneralPane(controller: controller) },
                .permissions(note: "Switchtone learns which key moved, to pick its sound and its place. It never reads what you type, stores nothing about it and makes no network requests."),
                .about]
    }
}
