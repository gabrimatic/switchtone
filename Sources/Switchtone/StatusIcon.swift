import AppKit

/// Force Touch trackpad feedback, used the way the system uses it: a detent at a slider's ends, a tap when a
/// choice lands. The trackpad's own "Force Click and haptic feedback" setting still applies.
@MainActor
enum Haptics {
    static func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}

/// The menu bar icon: the keyboard with its sound rising. Quiet, the sound is gone and the keyboard stays
/// where it was. When Switchtone needs you, an exclamation mark is cut out of the keyboard.
@MainActor
enum StatusIcon {
    enum State: Equatable { case sounding, quiet, attention }

    static func image(_ state: State) -> NSImage {
        switch state {
        case .sounding: BrandMark.menuBarImage(description: "Switchtone, on")
        case .quiet: Mark.menuBarImage(BrandMark.quietMenuLayers, description: "Switchtone, quiet")
        case .attention: Mark.menuBarImage(BrandMark.attentionMenuLayers, description: "Switchtone, needs attention")
        }
    }
}
