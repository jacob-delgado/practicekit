/// What is recorded along with the song: nothing yet, a take of a
/// session's run perhaps waiting to start with Play once the microphone is
/// allowed; a take; or a take of the run. A take answers one pass of the
/// loop, so it ends as the loop moves on from that pass, or as the song is
/// moved elsewhere; a run's ends too as the run is marked. A ``Take`` is
/// one unbroken stretch of song frames, placed once by its ``TakeAnchor``,
/// so sound recorded after a wrap would play against the wrong place: to
/// record across passes, the recorder would cut one take per pass.
public enum RecordingAlong: Equatable, Sendable {
    /// Nothing is recorded, a take of the run waiting or not.
    case waiting(RunTake)
    /// A take, answering `pass` of the loop.
    case take(Pass)
    /// A take of the session's run, answering `pass` of the loop.
    case run(Pass)

    /// A take of a session's run before it starts.
    public enum RunTake: Equatable, Sendable {
        /// None asked for.
        case off
        /// Asked for, the microphone being asked for.
        case arming
        /// Armed: Play starts the run.
        case armed
    }

    /// The pass of the loop a take answers.
    public enum Pass: Equatable, Sendable {
        /// The pass playing as the take began, counted from 0.
        case playing(Int)
        /// The loop's first time again: the take began once the loop had
        /// played its last time, `played` of them, and Play's seek to the
        /// loop's start, which counts them again, is still to be taken up.
        case firstAgain(after: Int)

        /// The pass a take begun now answers, the loop having played
        /// `passes` times and playback stopped by itself for `halt`, if
        /// it did: the one playing, or, the loop having played its times,
        /// its first time again, which Play's seek to its start counts.
        public init(begunAfter passes: Int, halt: PracticeRenderer.Halt?) {
            self = halt == .passesDone ? .firstAgain(after: passes) : .playing(passes)
        }

        /// The pass once the loop has played `passes` times; nil once the
        /// take ends. A count that rises has moved on from the pass; one
        /// that falls was counted again by a seek or a new loop the take
        /// didn't start, unless it is Play's seek to the loop's start that
        /// the take awaits.
        func afterLoop(played passes: Int) -> Pass? {
            switch self {
            case .playing(let pass): passes == pass ? self : nil
            case .firstAgain(let played):
                switch passes {
                case played: self
                case ..<played: .playing(passes)
                default: nil
                }
            }
        }
    }

    /// Whether a take of a session's run is being recorded.
    public var isTheRun: Bool {
        guard case .run = self else { return false }
        return true
    }

    /// Whether a take of a session's run is arming, armed or being
    /// recorded: what Record this run for your teacher shows checked.
    public var isForTheRun: Bool {
        switch self {
        case .waiting(let runTake): runTake.isAskedFor
        case .run: true
        case .take: false
        }
    }

    /// Whether a take, of the run or not, is being recorded.
    public var isRecording: Bool {
        switch self {
        case .waiting: false
        case .take, .run: true
        }
    }

    /// What is recorded once the loop has played `passes` times, as the
    /// player counts them: nil once the take ends, the loop having moved
    /// on from the pass it answers.
    public func afterLoop(played passes: Int) -> RecordingAlong? {
        switch self {
        case .waiting: self
        case .take(let pass): pass.afterLoop(played: passes).map(RecordingAlong.take)
        case .run(let pass): pass.afterLoop(played: passes).map(RecordingAlong.run)
        }
    }

    /// What is recorded once the song is moved elsewhere, by a seek Play
    /// or Record didn't make: nil for a take, which ends there, as the
    /// rest of it would play against the wrong place; anything else waits
    /// on.
    public var afterSeek: RecordingAlong? {
        isRecording ? nil : self
    }
}

extension RecordingAlong.RunTake {
    /// Whether a take of the run is asked for: arming or armed.
    public var isAskedFor: Bool { self != .off }
}
