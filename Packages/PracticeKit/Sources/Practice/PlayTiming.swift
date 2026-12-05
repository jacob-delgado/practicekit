import Foundation

/// How the rig's playing is counted around a session: playing outside a
/// session is free play (kept for the person to count as practice), and
/// playing inside one is part of the session. Off or playing, each in a
/// session or not, so a rig started mid-session is never free play and
/// playing on after a session counts from its end.
public enum PlayTiming: Equatable, Sendable {
    /// The rig is off, no session underway.
    case off
    /// The rig is off, a session underway.
    case offInSession
    /// Free play since this moment.
    case freePlay(since: Date)
    /// Playing within a session.
    case inSession

    /// The rig started at `date`.
    public mutating func rigStarted(at date: Date) {
        switch self {
        case .off: self = .freePlay(since: date)
        case .offInSession: self = .inSession
        case .freePlay, .inSession: break
        }
    }

    /// The rig stopped at `date`: the stretch of free play to keep, if any.
    public mutating func rigStopped(at date: Date) -> DateInterval? {
        switch self {
        case .freePlay(let since):
            self = .off
            return DateInterval(start: since, end: max(since, date))
        case .inSession:
            self = .offInSession
            return nil
        case .off, .offInSession:
            return nil
        }
    }

    /// A session started at `date`: the free play before it, to keep, if
    /// the rig was playing.
    public mutating func sessionStarted(at date: Date) -> DateInterval? {
        switch self {
        case .off:
            self = .offInSession
            return nil
        case .freePlay(let since):
            self = .inSession
            return DateInterval(start: since, end: max(since, date))
        case .offInSession, .inSession:
            return nil
        }
    }

    /// The session ended at `date`: playing on is free play from now.
    public mutating func sessionEnded(at date: Date) {
        switch self {
        case .offInSession: self = .off
        case .inSession: self = .freePlay(since: date)
        case .off, .freePlay: break
        }
    }
}
