import Foundation

/// The whole session's running time, which stops while paused and for good
/// once the session ends.
public struct SessionClock: Equatable, Sendable {
    /// Where the session is.
    public enum State: Equatable, Sendable {
        /// Practicing.
        case running
        /// Paused since this time.
        case paused(since: Date)
        /// Finished at this time; the clock no longer moves.
        case ended(at: Date)
    }

    /// When the session started.
    public let startedAt: Date
    /// Where the session is.
    public private(set) var state = State.running
    private var pausedSeconds: TimeInterval = 0

    /// A clock started at `date`.
    public init(startedAt date: Date) {
        startedAt = date
    }

    /// Whether the clock is paused.
    public var isPaused: Bool {
        if case .paused = state { true } else { false }
    }

    /// Whether the session has ended.
    public var isEnded: Bool {
        if case .ended = state { true } else { false }
    }

    /// The seconds practiced by `now`, leaving out the pauses.
    public func elapsed(at now: Date) -> TimeInterval {
        let stop: Date =
            switch state {
            case .running: now
            case .paused(let since): since
            case .ended(let at): at
            }
        return max(0, stop.timeIntervalSince(startedAt) - pausedSeconds)
    }

    /// The seconds spent paused by `now`.
    public func paused(at now: Date) -> TimeInterval {
        if case .paused(let since) = state { return pausedSeconds + now.timeIntervalSince(since) }
        return pausedSeconds
    }

    /// Pauses at `date`; only a running clock pauses.
    public mutating func pause(at date: Date) {
        if state == .running { state = .paused(since: date) }
    }

    /// Resumes at `date`; only a paused clock resumes.
    public mutating func resume(at date: Date) {
        guard case .paused(let since) = state else { return }
        pausedSeconds += date.timeIntervalSince(since)
        state = .running
    }

    /// Ends the session at `date`. Ending while paused counts the pause as
    /// paused time and the practice as ending where the pause began.
    public mutating func end(at date: Date) {
        switch state {
        case .running:
            state = .ended(at: date)
        case .paused(let since):
            pausedSeconds += date.timeIntervalSince(since)
            state = .ended(at: date)
        case .ended:
            break
        }
    }
}
