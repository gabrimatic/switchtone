import Carbon.HIToolbox
import CoreGraphics

/// Control-Option-Command-K, which turns the sounds on or off from any app.
///
/// It is a system hot key: the app in front never receives it, and it works before Input Monitoring is
/// allowed.
@MainActor
final class Shortcut {
    static let symbols = ["⌃", "⌥", "⌘", "K"]
    static let display = symbols.joined()
    static let spoken = "Control Option Command K"

    private nonisolated static let keyCode = Int64(kVK_ANSI_K)
    private nonisolated static let flags: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]

    /// Exactly these keys; with Shift added it is someone else's shortcut.
    nonisolated static func matches(keyCode: Int64, flags: CGEventFlags) -> Bool {
        keyCode == Self.keyCode && flags.intersection([.maskControl, .maskAlternate, .maskCommand, .maskShift]) == Self.flags
    }

    private let action: @MainActor () -> Void
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(_ action: @escaping @MainActor () -> Void) { self.action = action }

    /// Lives as long as the app.
    func register() {
        guard hotKey == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue().action() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
        let id = EventHotKeyID(signature: 0x5377_746E, id: 1)   // 'Swtn'
        let status = RegisterEventHotKey(UInt32(Self.keyCode), UInt32(controlKey | optionKey | cmdKey), id, GetApplicationEventTarget(), 0, &hotKey)
        if installed != noErr || status != noErr {
            AppFacts.log("app").error("the shortcut could not be registered: \(installed, privacy: .public) \(status, privacy: .public)")
        }
    }
}
