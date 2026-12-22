import Synchronization

/// A value handed to a real-time thread, which takes it with a try-lock,
/// once a callback, and may still hold it until its callback ends. The
/// value it took last is kept here until it has taken a later one, so the
/// real-time thread never drops the last reference to it and frees
/// memory, however many hand-offs come between its callbacks.
public final class Handoff<Value: AnyObject & Sendable>: Sendable {
    private struct Slot {
        var current: Value?
        /// How many hand-offs there have been: `current`'s number.
        var handed = 0
        /// The number of the hand-off the real-time thread took last.
        var taken = 0
        /// The value the real-time thread took last, once replaced: it
        /// may hold it still.
        var held: Value?
    }

    private let slot = Mutex(Slot())

    /// Nothing handed over yet.
    public init() {}

    /// Hands `value` over in place of the current one. The value replaced
    /// is kept if the real-time thread took it, until it takes a later
    /// one; what it can no longer hold is let go here, on the caller's
    /// thread: the value it held before, once it took this one, or the
    /// value replaced, if it never took it.
    public func hand(_ value: Value?) {
        let released = slot.withLock { slot in
            let released: Value?
            if slot.taken == slot.handed {
                released = slot.held
                slot.held = slot.current
            } else {
                released = slot.current
            }
            slot.current = value
            slot.handed += 1
            return released
        }
        _ = released  // let go here, outside the lock
    }

    /// The value handed over, for the real-time thread, once a callback:
    /// nil while the main thread is handing one over, never waiting for
    /// it.
    public func take() -> Value? {
        slot.withLockIfAvailable { slot in
            slot.taken = slot.handed
            return slot.current
        }.flatMap { $0 }
    }
}
