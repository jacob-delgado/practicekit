/// What the song's player is doing, as the person, a session and the
/// song itself drive it: paused or playing, and what is recorded along
/// with it. One value, so a take is never recorded while the song is
/// paused, and Play with a take of a session's run armed starts the run.
///
/// The player's model holds it and changes it only through these
/// transitions. Each changes the value and says what the caller then does
/// to the player: where Play starts from, and whether a take ended, to
/// stop the input and keep it. One the mode doesn't take throws a
/// ``Refusal`` and leaves it as it was.
public enum SongPlayback: Equatable, Sendable {
    /// Paused, a take of a session's run waiting for Play or not.
    case paused(RunTake)
    /// Playing, with what is recorded along with it.
    case playing(RecordingAlong)

    /// A take of a session's run before it starts.
    public enum RunTake: Equatable, Sendable {
        /// None asked for.
        case off
        /// Asked for, the microphone being asked for.
        case arming
        /// Armed: Play starts the run.
        case armed
    }

    /// Where Play starts the song from.
    public enum Start: Equatable, Sendable {
        /// Where it is.
        case whereItIs
        /// The song's start: it played to its end.
        case songStart
        /// The loop's start: the loop played the times asked for.
        case loopStart

        /// Where Play starts once playback stopped by itself for `halt`,
        /// or nil while it can play: Play after the song's end starts it
        /// again, and after the loop's last time, the loop.
        public init(after halt: PracticeRenderer.Halt?) {
            switch halt {
            case nil: self = .whereItIs
            case .endOfSong: self = .songStart
            case .passesDone: self = .loopStart
            }
        }
    }

    /// Why a transition wasn't taken.
    public enum Refusal: Error, Equatable, Sendable {
        /// The song is playing already.
        case playing
        /// The song is paused.
        case paused
        /// A take of the run is arming or armed: Play starts the run.
        case runArmed
        /// A take is being recorded.
        case recording
        /// No take is being recorded.
        case notRecording
        /// No take of the run is arming or armed.
        case runNotArmed
        /// No take of the run is arming: the microphone answered late.
        case notArming
        /// The take being recorded, if any, isn't the run's.
        case notTheRun
    }

    /// Whether the song is playing.
    public var isPlaying: Bool {
        if case .playing = self { true } else { false }
    }

    /// What is recorded along with the song, playing or not.
    public var recording: RecordingAlong {
        switch self {
        case .paused(.off): .off
        case .paused(.arming): .arming
        case .paused(.armed): .armed
        case .playing(let along): along
        }
    }
}

/// Play and pause.
extension SongPlayback {
    /// Play, the song paused: it plays, a take of the run still arming
    /// as it was. Returns where from, once playback stopped by itself for
    /// `halt`. With the run's take armed, Play starts the run instead
    /// (``startTheRun(answering:)``).
    public mutating func play(after halt: PracticeRenderer.Halt?) throws(Refusal) -> Start {
        switch self {
        case .playing: throw .playing
        case .paused(.armed): throw .runArmed
        case .paused(.off): self = .playing(.off)
        case .paused(.arming): self = .playing(.arming)
        }
        return Start(after: halt)
    }

    /// Pause, or the song stopped by itself: a take being recorded ends,
    /// and one of the run arming or armed waits on. Returns whether a take
    /// ended, for the caller to stop the input and keep it.
    public mutating func pause() throws(Refusal) -> Bool {
        guard case .playing(let along) = self else { throw .paused }
        switch along {
        case .off: self = .paused(.off)
        case .arming: self = .paused(.arming)
        case .armed: self = .paused(.armed)
        case .take, .run:
            self = .paused(.off)
            return true
        }
        return false
    }
}

/// Recording a take, and where it ends.
extension SongPlayback {
    /// Record, no take being recorded: a take answering `pass` begins,
    /// and a take of the run arming is no longer asked for. From paused
    /// the song plays too: returns where from, once playback stopped by
    /// itself for `halt`, or nil when it was playing already.
    public mutating func beginTake(
        answering pass: RecordingAlong.Pass, after halt: PracticeRenderer.Halt?
    ) throws(Refusal) -> Start? {
        switch self {
        case .paused(.armed), .playing(.armed): throw .runArmed
        case .playing(.take), .playing(.run): throw .recording
        case .paused(.off), .paused(.arming):
            self = .playing(.take(pass))
            return Start(after: halt)
        case .playing(.off), .playing(.arming):
            self = .playing(.take(pass))
            return nil
        }
    }

    /// Stop Recording, the song left, or the app quitting: the take being
    /// recorded, the run's or not, ends, and the song plays on.
    public mutating func endTake() throws(Refusal) {
        guard case .playing(let along) = self, along.isRecording else { throw .notRecording }
        self = .playing(.off)
    }

    /// The loop has played `passes` times, as the player counts them: a
    /// take ends as the loop moves on from the pass it answers
    /// (``RecordingAlong/afterLoop(played:)``). Returns whether it did.
    public mutating func loopPlayed(times passes: Int) -> Bool {
        guard case .playing(let along) = self else { return false }
        guard let next = along.afterLoop(played: passes) else {
            self = .playing(.off)
            return true
        }
        self = .playing(next)
        return false
    }

    /// The person moved the song elsewhere, not Play or Record: a take
    /// ends there, as the rest of it would play against the wrong place.
    /// Returns whether one did.
    public mutating func movedElsewhere() -> Bool {
        guard case .playing(let along) = self, along.afterSeek == nil else { return false }
        self = .playing(.off)
        return true
    }
}

/// A take of a session's run (Record this run for your teacher).
extension SongPlayback {
    /// Asked for: arming while the microphone is asked for, playing or
    /// paused.
    public mutating func armTheRun() throws(Refusal) {
        switch self {
        case .paused(.off): self = .paused(.arming)
        case .playing(.off): self = .playing(.arming)
        case .paused(.arming), .paused(.armed), .playing(.arming), .playing(.armed):
            throw .runArmed
        case .playing(.take), .playing(.run): throw .recording
        }
    }

    /// The microphone's answer for the run's take arming: armed if
    /// allowed, otherwise not asked for.
    public mutating func microphoneAnswered(allowed: Bool) throws(Refusal) {
        switch self {
        case .paused(.arming): self = .paused(allowed ? .armed : .off)
        case .playing(.arming): self = .playing(allowed ? .armed : .off)
        case .paused(.off), .paused(.armed), .playing(.off), .playing(.armed), .playing(.take),
            .playing(.run):
            throw .notArming
        }
    }

    /// No longer asked for, or the microphone refused as the run starts:
    /// a take of the run arming or armed isn't made.
    public mutating func disarmTheRun() throws(Refusal) {
        switch self {
        case .paused(.arming), .paused(.armed): self = .paused(.off)
        case .playing(.arming), .playing(.armed): self = .playing(.off)
        case .paused(.off), .playing(.off), .playing(.take), .playing(.run): throw .runNotArmed
        }
    }

    /// The armed take of the run starts, answering `pass`: the song plays
    /// from the top, counted in, recorded from the first click.
    public mutating func startTheRun(answering pass: RecordingAlong.Pass) throws(Refusal) {
        switch self {
        case .paused(.armed), .playing(.armed): self = .playing(.run(pass))
        case .paused(.off), .paused(.arming), .playing(.off), .playing(.arming), .playing(.take),
            .playing(.run):
            throw .runNotArmed
        }
    }

    /// The session marked the run: its take ends, and the song plays on.
    public mutating func runMarked() throws(Refusal) {
        guard case .playing(.run) = self else { throw .notTheRun }
        self = .playing(.off)
    }

    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: one arming or armed isn't made,
    /// and one recorded ends. Returns whether a take ended.
    public mutating func endTheRun() throws(Refusal) -> Bool {
        switch self {
        case .paused(.arming), .paused(.armed): self = .paused(.off)
        case .playing(.arming), .playing(.armed): self = .playing(.off)
        case .playing(.run):
            self = .playing(.off)
            return true
        case .paused(.off), .playing(.off), .playing(.take): throw .notTheRun
        }
        return false
    }
}
