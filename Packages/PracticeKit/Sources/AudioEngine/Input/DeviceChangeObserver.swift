@preconcurrency import AVFoundation
import CoreAudio

/// Hears when the sound devices change under an engine (an audio
/// interface plugged in or out, another input or output chosen in System
/// Settings) and tells its owner, on the main actor. The engine has
/// stopped itself by then and uninitialized, its nodes still connected at
/// the formats from before: the owner starts it again, connecting it anew
/// where the formats changed, or says it can't.
@MainActor
public final class DeviceChangeObserver {
    private let token: any NSObjectProtocol

    /// Tells `changed` each time `engine`'s devices change, for as long
    /// as the observer is kept.
    public init(engine: AVAudioEngine, changed: @escaping @MainActor @Sendable () -> Void) {
        token = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil,
            using: Self.handler(changed))
    }

    isolated deinit {
        NotificationCenter.default.removeObserver(token)
    }

    /// The handler, made outside the main actor: the engine posts on an
    /// internal queue of its own, where a main-actor closure would trap.
    /// The owner acts after, on the main actor: starting or tearing down
    /// the engine on that queue can deadlock (AVAudioEngine's
    /// `AVAudioEngineConfigurationChangeNotification`), and the queue
    /// mustn't wait for the main actor either, so the change is sent on
    /// in a task rather than awaited there.
    private nonisolated static func handler(
        _ changed: @escaping @MainActor @Sendable () -> Void
    ) -> @Sendable (Notification) -> Void {
        { _ in Task { @MainActor in changed() } }
    }
}

/// Hears the Mac's default sound input change, as an input is plugged in
/// where there was none or another is chosen in Sound settings, and tells
/// its owner, on the main actor. An engine whose input had no channels
/// never started, and an engine's own change comes from its running
/// input and output (`AVAudioEngineConfigurationChange`), so an input
/// that found none to hear hears of the one that comes through this.
@MainActor
public final class DefaultInputObserver {
    /// Core Audio wouldn't take the listener.
    public struct Failure: Error, Equatable {
        /// Core Audio's answer.
        public let status: OSStatus
    }

    private let listener: AudioObjectPropertyListenerBlock
    private static let defaultInput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultInputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    /// Tells `changed` each time the Mac's default input changes, for as
    /// long as the observer is kept; throws when Core Audio won't listen.
    public init(changed: @escaping @MainActor @Sendable () -> Void) throws(Failure) {
        listener = Self.handler(changed)
        var address = Self.defaultInput
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, nil, listener)
        guard status == noErr else { throw Failure(status: status) }
    }

    isolated deinit {
        var address = Self.defaultInput
        // Its status unread: one Core Audio refuses was never added, and
        // the observer goes either way.
        _ = AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &address, nil, listener)
    }

    /// The listener, made outside the main actor: Core Audio calls it on
    /// a thread of its own, where a main-actor closure would trap, so the
    /// change is sent on in a task rather than awaited there.
    private nonisolated static func handler(
        _ changed: @escaping @MainActor @Sendable () -> Void
    ) -> AudioObjectPropertyListenerBlock {
        { _, _ in Task { @MainActor in changed() } }
    }
}
