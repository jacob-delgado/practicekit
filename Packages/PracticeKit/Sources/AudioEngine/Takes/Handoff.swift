import Synchronization

/// A value handed to a real-time thread, which takes it with a try-lock
/// and may still hold it for one callback after it is replaced. The value
/// replaced is kept here until the next hand-off, so the real-time thread
/// never drops the last reference to it and frees memory.
public final class Handoff<Value: AnyObject & Sendable>: Sendable {
    private struct Slot {
        var current: Value?
        /// The value handed over before `current`, kept a hand-off longer.
        var retired: Value?
    }

    private let slot = Mutex(Slot())

    /// Nothing handed over yet.
    public init() {}

    /// Hands `value` over in place of the current one, which is kept until
    /// the next hand-off; the one kept before is let go here, on the
    /// caller's thread.
    public func hand(_ value: Value?) {
        let released = slot.withLock { slot in
            let released = slot.retired
            slot.retired = slot.current
            slot.current = value
            return released
        }
        _ = released  // let go here, outside the lock
    }

    /// The value handed over, for the real-time thread: nil while the main
    /// thread is handing one over, never waiting for it.
    public func take() -> Value? {
        slot.withLockIfAvailable { $0.current }.flatMap { $0 }
    }
}
