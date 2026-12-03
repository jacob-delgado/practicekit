import Foundation

/// Keeps the display awake and the Mac from sleeping while held: the
/// guitarist's hands are on the guitar, not the trackpad (#34).
@MainActor
final class WakeLock {
    private var activity: (any NSObjectProtocol)?
    private let reason: String

    init(reason: String) {
        self.reason = reason
    }

    /// Holds or releases the lock.
    func hold(_ held: Bool) {
        if held, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleDisplaySleepDisabled, .idleSystemSleepDisabled],
                reason: reason)
        } else if !held, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
    }

    isolated deinit {
        hold(false)
    }
}
