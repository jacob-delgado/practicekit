import Foundation

/// The whole session's running time, which stops while paused.
public struct SessionClock: Equatable, Sendable {
    /// When the session started.
    public let startedAt: Date
    private var pausedAt: Date?
    private var pausedSeconds: TimeInterval = 0

    /// A clock started at `date`.
    public init(startedAt date: Date) {
        startedAt = date
    }

    /// Whether the clock is paused.
    public var isPaused: Bool { pausedAt != nil }

    /// The seconds practiced by `now`, leaving out the pauses.
    public func elapsed(at now: Date) -> TimeInterval {
        let end = pausedAt ?? now
        return max(0, end.timeIntervalSince(startedAt) - pausedSeconds)
    }

    /// The seconds spent paused by `now`.
    public func paused(at now: Date) -> TimeInterval {
        pausedSeconds + (pausedAt.map { now.timeIntervalSince($0) } ?? 0)
    }

    /// Pauses at `date`; pausing while paused changes nothing.
    public mutating func pause(at date: Date) {
        if pausedAt == nil { pausedAt = date }
    }

    /// Resumes at `date`; resuming while running changes nothing.
    public mutating func resume(at date: Date) {
        guard let pausedAt else { return }
        pausedSeconds += date.timeIntervalSince(pausedAt)
        self.pausedAt = nil
    }
}
