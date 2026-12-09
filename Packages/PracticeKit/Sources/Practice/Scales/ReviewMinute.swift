import Foundation

/// The minute of a passed scale's review (docs/design.md, *Guided step
/// views*): counted in by the click, counted down (held while the session
/// is paused), then over. Its first run, from memory, is judged on its
/// own; the rest of the minute is played relaxed, with nothing to count
/// at its end.
public enum ReviewMinute: Equatable, Sendable {
    /// Not started.
    case ready
    /// Counting in until `until`, then a minute of `minute` seconds.
    case countingIn(until: Date, minute: TimeInterval)
    /// Counting down to `until`.
    case running(until: Date)
    /// Held with this many seconds left.
    case held(remaining: TimeInterval)
    /// Played.
    case over

    /// Why a change couldn't happen.
    public enum Failure: Error, Equatable {
        case notReady, notRunning, notHeld
    }

    /// Seconds left in the minute by `now`, all of it while counting in;
    /// nil when no minute is under way.
    public func remaining(at now: Date) -> TimeInterval? {
        switch self {
        case .countingIn(let until, let minute):
            now < until ? minute : max(0, (until + minute).timeIntervalSince(now))
        case .running(let until): max(0, until.timeIntervalSince(now))
        case .held(let remaining): remaining
        case .ready, .over: nil
        }
    }

    /// Seconds left in the count-in by `now`; nil once it is over, or
    /// when there is none.
    public func countInRemaining(at now: Date) -> TimeInterval? {
        guard case .countingIn(let until, _) = self, now < until else { return nil }
        return until.timeIntervalSince(now)
    }

    /// Starts a minute of `seconds` at `date`, after `countIn` seconds of
    /// count-in.
    public mutating func start(
        at date: Date, seconds: TimeInterval = 60, countIn: TimeInterval = 0
    ) throws(Failure) {
        guard self == .ready else { throw .notReady }
        self =
            countIn > 0
            ? .countingIn(until: date + countIn, minute: seconds)
            : .running(until: date + seconds)
    }

    /// Holds a running minute at `date`. One still counting in waits to be
    /// started again, count-in and all: the run from memory hadn't begun.
    public mutating func hold(at date: Date) throws(Failure) {
        switch self {
        case .countingIn: self = .ready
        case .running(let until): self = .held(remaining: max(0, until.timeIntervalSince(date)))
        case .ready, .held, .over: throw .notRunning
        }
    }

    /// Ends a minute under way with nothing counted, so it can start
    /// again.
    public mutating func stop() throws(Failure) {
        switch self {
        case .countingIn, .running, .held: self = .ready
        case .ready, .over: throw .notRunning
        }
    }

    /// Runs a held minute on from `date`.
    public mutating func resume(at date: Date) throws(Failure) {
        guard case .held(let remaining) = self else { throw .notHeld }
        self = .running(until: date + remaining)
    }

    /// Advances to `date`: a count-in over starts its minute from the
    /// count-in's end; true when a running minute has just run out.
    public mutating func tick(at date: Date) -> Bool {
        if case .countingIn(let until, let minute) = self, date >= until {
            self = .running(until: until + minute)
        }
        guard case .running(let until) = self, date >= until else { return false }
        self = .over
        return true
    }
}
