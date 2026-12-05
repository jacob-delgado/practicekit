import Foundation

/// The one-minute changes drill (docs/design.md, *Guided step views*): a
/// change chosen, a minute counted down (held while the session is
/// paused), then the count of clean changes saved. One value, so there is
/// never a minute without a change, and a minute is never both running
/// and waiting for its count.
public enum MinuteDrill: Equatable, Sendable {
    /// Where the minute is.
    public enum Minute: Equatable, Sendable {
        /// Not started.
        case ready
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

    /// Seconds left in a running or held minute by `now`; nil otherwise.
    public func remaining(at now: Date) -> TimeInterval? {
        switch self {
        case .chosen(_, .running(let until)): max(0, until.timeIntervalSince(now))
        case .chosen(_, .held(let remaining)): remaining
        default: nil
        }
    }

    /// Chooses `change`, ready for a new minute.
    public mutating func choose(_ change: ChordChange) {
        self = .chosen(change, .ready)
    }

    /// Starts a minute of `seconds` at `date`, from ready or after one saved.
    public mutating func start(at date: Date, seconds: TimeInterval = 60) throws(Failure) {
        guard case .chosen(let change, let minute) = self else { throw .noChange }
        switch minute {
        case .ready, .saved: self = .chosen(change, .running(until: date + seconds))
        default: throw .notReady
        }
    }

    /// Holds a running minute at `date`.
    public mutating func hold(at date: Date) throws(Failure) {
        guard case .chosen(let change, .running(let until)) = self else { throw .notRunning }
        self = .chosen(change, .held(remaining: max(0, until.timeIntervalSince(date))))
    }

    /// Runs a held minute on from `date`.
    public mutating func resume(at date: Date) throws(Failure) {
        guard case .chosen(let change, .held(let remaining)) = self else { throw .notHeld }
        self = .chosen(change, .running(until: date + remaining))
    }

    /// Advances to `date`: true when a running minute has just run out.
    public mutating func tick(at date: Date) -> Bool {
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
