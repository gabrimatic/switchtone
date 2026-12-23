import CoreAudio
import Foundation

/// Watches one Core Audio property and calls back on a queue until it is let go.
///
/// It uses the function-pointer listener on purpose: Swift hands Core Audio a new block on every call, so
/// a listener added with `AudioObjectAddPropertyListenerBlock` can never be removed again.
final class AudioListener: @unchecked Sendable {
    private final class Context: Sendable {
        let queue: DispatchQueue
        let onChange: @Sendable () -> Void

        init(queue: DispatchQueue, onChange: @escaping @Sendable () -> Void) {
            self.queue = queue
            self.onChange = onChange
        }
    }

    private static let callback: AudioObjectPropertyListenerProc = { _, _, _, context in
        guard let context else { return noErr }
        let target = Unmanaged<Context>.fromOpaque(context).takeUnretainedValue()
        target.queue.async(execute: target.onChange)
        return noErr
    }

    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let context: Context

    /// Nil when the object has no such property or refuses a listener.
    init?(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
          queue: DispatchQueue, onChange: @escaping @Sendable () -> Void) {
        self.object = object
        address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        context = Context(queue: queue, onChange: onChange)
        guard AudioObjectHasProperty(object, &address),
              AudioObjectAddPropertyListener(object, &address, Self.callback, Unmanaged.passUnretained(context).toOpaque()) == noErr else { return nil }
    }

    deinit {
        AudioObjectRemovePropertyListener(object, &address, Self.callback, Unmanaged.passUnretained(context).toOpaque())
        // A call that is already on its way still finds its context.
        let context = context
        context.queue.asyncAfter(deadline: .now() + 1) { withExtendedLifetime(context) {} }
    }
}
