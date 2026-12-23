@preconcurrency import AVFoundation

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
