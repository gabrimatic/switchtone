import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The menu bar icon and the panel under it.
///
/// The panel takes the keyboard without making Switchtone the active app, so the app in use keeps its
/// place and gets the keyboard back the moment the panel goes. Esc, a click anywhere else, another Space and
/// a second click on the icon close it.
@MainActor
final class PanelController: NSObject {
    private let controller: AppController
    private let item: NSStatusItem
    private var window: PanelWindow?
    private var state = PanelState()
    private var monitors: [Any] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var fading: Task<Void, Never>?

    var button: NSStatusBarButton? { item.button }

    init(controller: AppController) {
        self.controller = controller
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        if #available(macOS 27.0, *) {
            // The system says when to open and when to close, so the icon behaves like the system's own: it
            // stays lit while the panel is up, and the menu bar's keyboard navigation reaches it.
            item.expandedInterfaceDelegate = self
        } else if let button = item.button {
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        }
    }

    /// Takes the icon out of the menu bar.
    func remove() {
        close(animated: false)
        // The menu bar's own word that the session is over may come after the icon is gone.
        dismiss(animated: false)
        NSStatusBar.system.removeStatusItem(item)
    }

    // MARK: Opening and closing

    @objc private func clicked() {
        if window != nil { close() } else if !toggledWithOption() { open() }
    }

    /// Option-click turns the sounds on or off and opens nothing.
    private func toggledWithOption() -> Bool {
        guard NSEvent.modifierFlags.contains(.option) else { return false }
        controller.toggleFromAfar()
        return true
    }

    private func open() {
        guard window == nil, let screen = item.button?.window?.screen ?? NSScreen.main else { return }
        fading?.cancel()
        let state = PanelState()
        self.state = state
        let window = PanelWindow()
        let hosting = FirstClickHostingView(rootView: PanelView(controller: controller, state: state, actions: PanelActions(
            settings: { [weak self] in self?.close(); SettingsWindow.shared.show() },
            quit: { NSApp.terminate(nil) })))
        // The window is taller than the panel and clear around it, so a notice can open and close inside it
        // at the display's own rate. Clicks on the clear part fall through to what is behind.
        hosting.sizingOptions = []
        window.contentView = hosting
        window.onKeyDown = { [weak self] in self?.keyDown($0) ?? false }
        window.setFrame(frame(on: screen), display: false)
        self.window = window
        window.makeKeyAndOrderFront(nil)
        AppWindows.clearInitialFocus(window)
        if #unavailable(macOS 27.0) { DispatchQueue.main.async { [item] in item.button?.highlight(true) } }
        watch(window)
        // On the next turn, so the first frame is on screen before anything else is asked of this thread.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window else { return }
            withAnimation(Look.reduceMotion ? .easeOut(duration: 0.12) : .snappy(duration: 0.22, extraBounce: 0)) { state.appeared = true }
            self.controller.surface(.panel, isOpen: true)
        }
    }

    /// Under the icon, centred on it and fully on screen.
    private func frame(on screen: NSScreen) -> NSRect {
        let area = screen.visibleFrame, margin = PanelView.margin, width = PanelView.width
        let anchor = item.button?.window?.frame
        // An icon the menu bar has no room for sits off the screen: the corner it belongs to stands in.
        let onScreen = anchor.map { screen.frame.insetBy(dx: -1, dy: -40).contains(NSPoint(x: $0.midX, y: $0.midY)) } ?? false
        let middle = onScreen ? anchor!.midX : area.maxX - width / 2 - 8
        let x = min(max(middle - width / 2, area.minX + 8), area.maxX - width - 8)
        let height = min(area.height, 720)
        return NSRect(x: x - margin, y: area.maxY - height, width: width + 2 * margin, height: height)
    }

    func close(animated: Bool = true) {
        if #available(macOS 27.0, *), let session = item.expandedInterfaceSession { return session.cancel() }
        dismiss(animated: animated)
    }

    /// The panel fades out where it stands.
    private func dismiss(animated: Bool) {
        guard let window else { return }
        self.window = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        if #unavailable(macOS 27.0) { item.button?.highlight(false) }
        controller.surface(.panel, isOpen: false)
        window.ignoresMouseEvents = true
        guard animated else { return Self.release(window) }
        // The keyboard goes back to the app in use now, not after the fade: the next key may be close.
        window.takesKeys = false
        window.orderOut(nil)
        window.orderFrontRegardless()
        let length = 0.13
        withAnimation(.easeIn(duration: length)) { state.appeared = false }
        fading = Task { @MainActor in
            try? await Task.sleep(for: .seconds(length + 0.02))
            Self.release(window)
        }
    }

    /// The panel's SwiftUI tree goes with it; it is built again in a moment when it next opens.
    private static func release(_ window: NSWindow) {
        window.orderOut(nil)
        window.contentView = nil
        AppWindows.release(window)
    }

    // MARK: Clicks and keys

    private func watch(_ window: PanelWindow) {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let elsewhere = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedElsewhere() }
        }) { monitors.append(elsewhere) }
        if let here = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { [weak self, weak window] event in
            MainActor.assumeIsolated {
                guard let self, let window else { return }
                // In the clear part of the window, or in another window of Switchtone's.
                let inside = event.window === window && self.state.card.contains(window.contentView?.convert(event.locationInWindow, from: nil) ?? .zero)
                if !inside { self.clickedElsewhere() }
            }
            return event
        }) { monitors.append(here) }
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ object: Any? = nil) {
            observers.append((center, center.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }))
        }
        observe(.default, NSWindow.didResignKeyNotification, window)
        observe(.default, NSApplication.didChangeScreenParametersNotification)
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification)
    }

    private func clickedElsewhere() {
        // Before macOS 27 a click on the icon is the button's to answer.
        if #unavailable(macOS 27.0), let icon = item.button?.window?.frame, icon.contains(NSEvent.mouseLocation) { return }
        close()
    }

    /// The panel's own keys. Left and right are the menu bar's: they move to the next icon, as from any menu.
    /// With a control focused (Keyboard navigation on), the others are its.
    private func keyDown(_ event: NSEvent) -> Bool {
        let key = Int(event.keyCode), model = controller.model
        switch event.modifierFlags.intersection([.command, .option, .control, .shift]) {
        case .command:
            switch event.charactersIgnoringModifiers {
            case ",": close(); SettingsWindow.shared.show()
            case "w": close()
            case "q": NSApp.terminate(nil)
            default: return false
            }
            return true
        case []:
            if key == kVK_Escape { close(); return true }
            guard let window, window.firstResponder === window else { return false }
            switch key {
            case kVK_ANSI_1: controller.choose(.linear, audition: true)
            case kVK_ANSI_2: controller.choose(.tactile, audition: true)
            case kVK_ANSI_3: controller.choose(.clicky, audition: true)
            case kVK_UpArrow, kVK_DownArrow:
                let steps = (model.volume * 20).rounded() + (key == kVK_UpArrow ? 1 : -1)
                controller.setVolume(min(max(steps / 20, 0), 1), final: !event.isARepeat)
            case kVK_Space:
                if !event.isARepeat { controller.setEnabled(!model.enabled) }
            default: return false
            }
            return true
        default: return false
        }
    }
}

@available(macOS 27.0, *)
extension PanelController: @MainActor NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin expandedInterfaceSession: NSStatusItemExpandedInterfaceSession) {
        if toggledWithOption() { expandedInterfaceSession.cancel() } else { open() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) { dismiss(animated: animated) }
}

/// What the panel controller and the panel's view tell each other.
@MainActor @Observable
final class PanelState {
    var appeared = false
    /// Where the panel is drawn inside its window, from the top left.
    @ObservationIgnored var card = CGRect.zero
}

/// Takes the keyboard while the app in use stays the active one.
final class PanelWindow: NSPanel {
    var onKeyDown: ((NSEvent) -> Bool)?
    var takesKeys = true

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        title = "Switchtone"
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        // Hide Others must not take this off the screen.
        canHide = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { takesKeys }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKeyDown?(event) == true { return }
        super.sendEvent(event)
    }
}

/// Takes the first click, so a control works while another app is active.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
