/// What is recorded along with the song: nothing, a take, or a take of a
/// session's run, armed to start with Play once the microphone is
/// allowed. A take answers one pass of the loop, so it ends as the loop
/// wraps past the pass it began in; a run's ends too as the run is marked.
public enum RecordingAlong: Equatable, Sendable {
    /// Nothing is recorded.
    case off
    /// Arming a take of the run, the microphone being asked for.
    case arming
    /// A take of the run waits for Play.
    case armed
    /// A take, begun in the loop's pass `pass`, counted from 0.
    case take(pass: Int)
    /// A take of the session's run, begun in the loop's pass `pass`.
    case run(pass: Int)

    /// Whether a take of a session's run is being recorded.
    public var isTheRun: Bool {
        guard case .run = self else { return false }
        return true
    }

    /// Whether a take of a session's run is arming, armed or being
    /// recorded: what Record this run for your teacher shows checked.
    public var isForTheRun: Bool {
        switch self {
        case .arming, .armed, .run: true
        case .off, .take: false
        }
    }

    /// The loop pass the take began in; nil while nothing is recorded.
    public var pass: Int? {
        switch self {
        case .off, .arming, .armed: nil
        case .take(let pass), .run(let pass): pass
        }
    }

    /// What is recorded once the loop has played `passes` times, as the
    /// player counts them: nil once the take ends, the loop having wrapped
    /// past the pass it began in. A count that falls, as Play's seek to the
    /// loop's start after its last time counts its passes again, is the
    /// take's pass from then on: it records on, through that pass.
    public func afterLoop(played passes: Int) -> RecordingAlong? {
        switch self {
        case .off, .arming, .armed: self
        case .take(let pass): passes > pass ? nil : .take(pass: passes)
        case .run(let pass): passes > pass ? nil : .run(pass: passes)
        }
    }
}
