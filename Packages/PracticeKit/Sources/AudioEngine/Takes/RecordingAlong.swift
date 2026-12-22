/// What is recorded along with the song: nothing yet, a take of a
/// session's run perhaps waiting to start with Play once the microphone is
/// allowed; a take; or a take of the run. A take answers one pass of the
/// loop, so it ends as the loop moves on from that pass, as the loop
/// changes, or as the song is moved elsewhere; a run's ends too as the run
/// is marked. A ``Take`` is one unbroken stretch of song frames, placed
/// once by its ``TakeAnchor``, so sound recorded after a wrap would play
/// against the wrong place: to record across passes, the recorder would
/// cut one take per pass.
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
        /// The loop's first time again: the take began as the loop's
        /// passes were to be counted again, `played` of them heard so far,
        /// and what counts them again is still to be taken up: Play's seek
        /// to the loop's start once it played its last time, or a new loop
        /// in a count-in.
        case firstAgain(after: Int)

        /// The pass a take begun now answers, the loop having played
        /// `passes` times and playback stopped by itself for `halt`, if
        /// it did: the one playing, or, the loop having played its times,
        /// its first time again, which Play's seek to its start counts.
        public init(begunAfter passes: Int, halt: PracticeRenderer.Halt?) {
            self = halt == .passesDone ? .firstAgain(after: passes) : .playing(passes)
        }

        /// The pass a take answers once the loop has played `passes`
        /// times, or where it ends. A count that rises has moved on from
        /// the pass, which ended at the loop's end; one that falls was
        /// counted again by a seek or a new loop the take didn't start,
        /// unless the take awaits it (``firstAgain(after:)``).
        func afterLoop(played passes: Int) -> Following {
            switch self {
            case .playing(let pass) where passes == pass: .answers(self)
            case .playing(let pass) where passes > pass: .ends(.atTheLoopsEnd)
            case .playing: .ends(.whereTheSongIs)
            case .firstAgain(let played) where passes == played: .answers(self)
            case .firstAgain(let played) where passes < played: .answers(.playing(passes))
            case .firstAgain: .ends(.atTheLoopsEnd)
            }
        }

        /// The pass a take begun again in a count-in answers once the loop
        /// changes under it, before any of the song is heard: the new
        /// loop's first, which the passes heard so far fall to.
        var countedAgain: Pass {
            let heard =
                switch self {
                case .playing(let pass): pass
                case .firstAgain(let played): played
                }
            return heard == 0 ? .playing(0) : .firstAgain(after: heard)
        }

        /// A take's pass once the loop has played on: still the one it
        /// answers, or over, and where the take ends.
        enum Following {
            case answers(Pass)
            case ends(LoopEnding)
        }
    }

    /// Where a take the loop's passes end stops.
    public enum LoopEnding: Equatable, Sendable {
        /// At the loop's end, where its pass ended: the loop moved on from
        /// it, so what was recorded since came round the loop again, and
        /// would play against the wrong place.
        case atTheLoopsEnd
        /// Where the song is: a seek or a new loop the take didn't start
        /// counted the loop's passes again, the song playing on from where
        /// it was.
        case whereTheSongIs
    }

    /// What is recorded once the loop has played on.
    public enum AfterLoop: Equatable, Sendable {
        /// Recording on, as the value says: nothing ends.
        case recordsOn(RecordingAlong)
        /// The take recorded ends, as the value says.
        case takeEnds(LoopEnding)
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
    /// player counts them: a take ends as its pass is over, the loop having
    /// moved on from it or counted its passes again.
    public func afterLoop(played passes: Int) -> AfterLoop {
        switch self {
        case .waiting: .recordsOn(self)
        case .take(let pass): Self.following(pass.afterLoop(played: passes), as: Self.take)
        case .run(let pass): Self.following(pass.afterLoop(played: passes), as: Self.run)
        }
    }

    /// What a take recorded `as` it is records on as, `following` its
    /// pass, or where it ends.
    private static func following(
        _ following: Pass.Following, as recorded: (Pass) -> RecordingAlong
    ) -> AfterLoop {
        switch following {
        case .answers(let pass): .recordsOn(recorded(pass))
        case .ends(let ending): .takeEnds(ending)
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
