import Foundation

/// The one-minute changes drill (docs/design.md, *Guided step views*): a
/// change chosen, a count-in, a minute counted down (held while the
/// session is paused), then the count of clean changes saved. One value,
/// so there is never a minute without a change, and a minute is never
/// both running and waiting for its count.
public enum MinuteDrill: Equatable, Sendable {
    /// Where the minute is.
    public enum Minute: Equatable, Sendable {
        /// Not started.
        case ready
        /// Counting in until `until`, then a minute of `minute` seconds.
        case countingIn(until: Date, minute: TimeInterval)
        /// Counting down to `until`.
        case running(until: Date)
        /// Held with this many seconds left.
        case held(remaining: TimeInterval)
        /// Over; waiting for how many clean changes.
        case counting
        /// Saved with this many changes.
        case saved(Int)
    }

    /// Why a change couldn't happen.
    public enum Failure: Error, Equatable {
        case noChange, notReady, notRunning, notHeld, notCounting, negativeCount
    }

    /// No change chosen yet.
    case none
    /// `ChordChange` chosen, its minute where `Minute` says.
    case chosen(ChordChange, Minute)

    /// The change chosen, if any.
    public var change: ChordChange? {
        if case .chosen(let change, _) = self { change } else { nil }
    }

    /// Seconds left in the minute by `now`, all of it while counting in;
    /// nil when no minute is under way.
    public func remaining(at now: Date) -> TimeInterval? {
        switch self {
        case .chosen(_, .countingIn(let until, let minute)):
            now < until ? minute : max(0, (until + minute).timeIntervalSince(now))
        case .chosen(_, .running(let until)): max(0, until.timeIntervalSince(now))
        case .chosen(_, .held(let remaining)): remaining
        default: nil
        }
    }

    /// Seconds left in the count-in by `now`; nil once it is over, or
    /// when there is none.
    public func countInRemaining(at now: Date) -> TimeInterval? {
        guard case .chosen(_, .countingIn(let until, _)) = self, now < until else { return nil }
        return until.timeIntervalSince(now)
    }

    /// Chooses `change`, ready for a new minute.
    public mutating func choose(_ change: ChordChange) {
        self = .chosen(change, .ready)
    }

    /// Starts a minute of `seconds` at `date`, after `countIn` seconds of
    /// count-in, from ready or after one saved.
    public mutating func start(
        at date: Date, seconds: TimeInterval = 60, countIn: TimeInterval = 0
    ) throws(Failure) {
        guard case .chosen(let change, let minute) = self else { throw .noChange }
        switch minute {
        case .ready, .saved:
            self =
                countIn > 0
                ? .chosen(change, .countingIn(until: date + countIn, minute: seconds))
                : .chosen(change, .running(until: date + seconds))
        default: throw .notReady
        }
    }

    /// Ends a minute under way at once, counting in, running or held,
    /// with no count to save: ready for another.
    public mutating func stop() throws(Failure) {
        guard case .chosen(let change, let minute) = self else { throw .noChange }
        switch minute {
        case .countingIn, .running, .held: self = .chosen(change, .ready)
        case .ready, .counting, .saved: throw .notRunning
        }
    }

    /// Starts a minute under way over from `date`, as ``start(at:seconds:countIn:)``
    /// does.
    public mutating func restart(
        at date: Date, seconds: TimeInterval = 60, countIn: TimeInterval = 0
    ) throws(Failure) {
        try stop()
        try start(at: date, seconds: seconds, countIn: countIn)
    }

    /// Holds a running minute at `date`. One still counting in waits to be
    /// started again, count-in and all: the person wasn't changing yet.
    public mutating func hold(at date: Date) throws(Failure) {
        switch self {
        case .chosen(let change, .countingIn): self = .chosen(change, .ready)
        case .chosen(let change, .running(let until)):
            self = .chosen(change, .held(remaining: max(0, until.timeIntervalSince(date))))
        default: throw .notRunning
        }
    }

    /// Runs a held minute on from `date`.
    public mutating func resume(at date: Date) throws(Failure) {
        guard case .chosen(let change, .held(let remaining)) = self else { throw .notHeld }
        self = .chosen(change, .running(until: date + remaining))
    }

    /// Advances to `date`: a count-in over starts its minute from the
    /// count-in's end; true when a running minute has just run out.
    public mutating func tick(at date: Date) -> Bool {
        if case .chosen(let change, .countingIn(let until, let minute)) = self, date >= until {
            self = .chosen(change, .running(until: until + minute))
        }
        guard case .chosen(let change, .running(let until)) = self, date >= until else {
            return false
        }
        self = .chosen(change, .counting)
        return true
    }

    /// Saves `count` clean changes once the minute is over; returns the
    /// change they were of.
    @discardableResult
    public mutating func save(_ count: Int) throws(Failure) -> ChordChange {
        guard case .chosen(let change, .counting) = self else { throw .notCounting }
        guard count >= 0 else { throw .negativeCount }
        self = .chosen(change, .saved(count))
        return change
    }
}
