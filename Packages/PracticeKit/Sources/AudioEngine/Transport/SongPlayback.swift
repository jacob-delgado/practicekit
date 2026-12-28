/// What the song's player is doing, as the person, a session and the
/// song itself drive it: paused or playing, and what is recorded along
/// with it. One value, so a take is never recorded while the song is
/// paused, and Play with a take of a session's run armed starts the run.
///
/// The player's model holds it and changes it only through these
/// transitions, each taken before the player is touched. Each changes the
/// value and says what the caller then does to the player: where Play
/// starts from, that the caller starts the run, or whether a take ended,
/// to stop the input and keep it. An effect that fails is undone by a
/// transition of its own (``takeFailedToStart(playingFrom:replacing:)``,
/// ``runFailedToStart()``). One the mode doesn't take throws a
/// ``Refusal`` and leaves it as it was.
public enum SongPlayback: Equatable, Sendable {
    /// Paused, a take of a session's run waiting for Play or not.
    case paused(RecordingAlong.RunTake)
    /// Playing, with what is recorded along with it.
    case playing(RecordingAlong)

    /// Where Play starts the song from.
    public enum Start: Equatable, Sendable {
        /// Where it is.
        case whereItIs
        /// The song's start: it played to its end.
        case songStart
        /// The loop's start: the loop played the times asked for.
        case loopStart

        /// Where Play starts, as playback last stopped by itself for
        /// `halt`, nil while it can play: where it is, or after the song's
        /// end its start, and after the loop's last time the loop's.
        public init(after halt: PracticeRenderer.Halt?) {
            switch halt {
            case nil: self = .whereItIs
            case .endOfSong: self = .songStart
            case .passesDone: self = .loopStart
            }
        }
    }

    /// What Play does.
    public enum PlayOutcome: Equatable, Sendable {
        /// The song plays, from `start`.
        case play(from: Start)
        /// A take of the run is armed: the caller starts the run
        /// (``startTheRun(answering:)``), playing and recording it.
        case startTheRun
    }

    /// What Record does.
    public enum RecordOutcome: Equatable, Sendable {
        /// A take begins, in place of `replacing`, the take of the run that
        /// waited, if any. Paused, the song plays too, from `playingFrom`;
        /// nil when it plays already. The caller starts the input, and if
        /// it can't, undoes this (``takeFailedToStart(playingFrom:replacing:)``).
        case takeBegins(playingFrom: Start?, replacing: RecordingAlong.RunTake)
        /// The take being recorded ends, the song playing on: the caller
        /// stops the input and keeps what it heard.
        case takeEnds
        /// A take of the run is armed: the caller starts the run
        /// (``startTheRun(answering:)``), playing and recording it.
        case startTheRun
    }

    /// Whether a transition ended a take: one that did leaves the caller
    /// to stop the input and keep what it heard.
    public enum TakeEnding: Equatable, Sendable {
        /// No take ended.
        case noTake
        /// The take being recorded ended.
        case takeEnds
        /// The run's take ended before any of the song was heard: the
        /// caller stops the input and keeps nothing, the run's take
        /// armed again for Play to count in once more.
        case takeUnmade
    }

    /// Why a transition wasn't taken.
    public enum Refusal: Error, Equatable, Sendable {
        /// The song is playing already.
        case alreadyPlaying
        /// The song is paused already.
        case alreadyPaused
        /// A take of the run is asked for already, arming or armed.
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

    /// Whether a take, of the run or not, is being recorded.
    public var isRecording: Bool {
        if case .playing(let along) = self { along.isRecording } else { false }
    }

    /// Whether a take of a session's run is being recorded.
    public var isTheRun: Bool {
        if case .playing(let along) = self { along.isTheRun } else { false }
    }

    /// Whether a take of a session's run is arming, armed or being
    /// recorded: what Record this run for your teacher shows checked.
    public var isForTheRun: Bool {
        switch self {
        case .paused(let runTake): runTake.isAskedFor
        case .playing(let along): along.isForTheRun
        }
    }

    /// Whether a take of a session's run is armed, for Play or Record to
    /// start it.
    public var isRunArmed: Bool {
        self == .paused(.armed) || self == .playing(.waiting(.armed))
    }
}

/// Play and pause.
extension SongPlayback {
    /// Play, the song paused: it plays, from where it is or, once
    /// playback stopped by itself for `halt`, from where that says, a take
    /// of the run still arming as it was. With the run's take armed, it is
    /// left as it is for the caller to start the run.
    public mutating func play(after halt: PracticeRenderer.Halt?) throws(Refusal) -> PlayOutcome {
        switch self {
        case .playing: throw .alreadyPlaying
        case .paused(.armed): return .startTheRun
        case .paused(.off): self = .playing(.waiting(.off))
        case .paused(.arming): self = .playing(.waiting(.arming))
        }
        return .play(from: Start(after: halt))
    }

    /// Pause, or the song stopped by itself: a take being recorded ends,
    /// and one of the run arming or armed waits on.
    public mutating func pause() throws(Refusal) -> TakeEnding {
        guard case .playing(let along) = self else { throw .alreadyPaused }
        switch along {
        case .waiting(let runTake):
            self = .paused(runTake)
            return .noTake
        case .take, .run:
            self = .paused(.off)
            return .takeEnds
        }
    }

    /// Pause while the song is counted in, none of it heard yet: as
    /// ``pause()``, except that the run's take isn't made and waits armed
    /// again, so the next Play counts in and records it from the top.
    public mutating func pauseCountingIn() throws(Refusal) -> TakeEnding {
        guard case .playing(.run) = self else { return try pause() }
        self = .paused(.armed)
        return .takeUnmade
    }
}

/// Recording a take, and where it ends.
extension SongPlayback {
    /// Record: with no take being recorded, a take answering `pass`
    /// begins, and a take of the run arming is no longer asked for; from
    /// paused the song plays too, from where it is or, once playback
    /// stopped by itself for `halt`, from where that says. With one
    /// recorded, Stop Recording ends it. With the run's take armed, it is
    /// left as it is for the caller to start the run.
    public mutating func record(
        answering pass: RecordingAlong.Pass, after halt: PracticeRenderer.Halt?
    ) -> RecordOutcome {
        switch self {
        case .paused(.armed), .playing(.waiting(.armed)):
            return .startTheRun
        case .playing(.take), .playing(.run):
            self = .playing(.waiting(.off))
            return .takeEnds
        case .paused(let runTake):
            self = .playing(.take(pass))
            return .takeBegins(playingFrom: Start(after: halt), replacing: runTake)
        case .playing(.waiting(let runTake)):
            self = .playing(.take(pass))
            return .takeBegins(playingFrom: nil, replacing: runTake)
        }
    }

    /// The take Record began couldn't start its input: what waited before
    /// waits again, `replacing`, paused if Record would have played the
    /// song (`playingFrom` not nil).
    public mutating func takeFailedToStart(
        playingFrom start: Start?, replacing runTake: RecordingAlong.RunTake
    ) throws(Refusal) {
        guard case .playing(.take) = self else { throw .notRecording }
        self = start == nil ? .playing(.waiting(runTake)) : .paused(runTake)
    }

    /// Stop Recording, the song left, or the app quitting: the take being
    /// recorded, the run's or not, ends, and the song plays on.
    public mutating func endTake() throws(Refusal) {
        guard case .playing(let along) = self, along.isRecording else { throw .notRecording }
        self = .playing(.waiting(.off))
    }

    /// The loop has played `passes` times, as the player counts them: a
    /// take ends as the loop moves on from the pass it answers, or counts
    /// its passes again, returning where it stops; nil while none ends
    /// (``RecordingAlong/afterLoop(played:)``).
    public mutating func loopPlayed(times passes: Int) -> RecordingAlong.LoopEnding? {
        guard case .playing(let along) = self else { return nil }
        switch along.afterLoop(played: passes) {
        case .recordsOn(let next):
            self = .playing(next)
            return nil
        case .takeEnds(let ending):
            self = .playing(.waiting(.off))
            return ending
        }
    }

    /// The person moved the song elsewhere, not Play or Record: a take
    /// ends there, as the rest of it would play against the wrong place.
    /// In the count-in, ``movedCountingIn()`` says what a move does.
    public mutating func movedElsewhere() -> TakeEnding {
        guard case .playing(let along) = self, along.afterSeek == nil else { return .noTake }
        self = .playing(.waiting(.off))
        return .takeEnds
    }

    /// The person changed the speed or pitch the song plays at (its Key,
    /// Match Your Tuner or the tuner's A), past the count-in: a take ends
    /// there and is kept, as it plays along only at the speed and pitch
    /// it was recorded at, and the rest of it would be played against
    /// another. In the count-in, none of the song heard yet, the song
    /// counts in again as at a move (``movedCountingIn()``).
    public mutating func playedOtherwise() -> TakeEnding {
        movedElsewhere()
    }

    /// The person moved the song elsewhere while it was counted in, none
    /// of it heard yet: it counts in again from there, as a move never
    /// changes whether the song is going. The run's take answers the same
    /// pass, recorded again from the new count-in's first click; any
    /// other take ends there, as ``movedElsewhere()`` says.
    public mutating func movedCountingIn() -> MoveCountingIn {
        if case .playing(.run) = self { return .runCountsInAgain }
        return movedElsewhere() == .takeEnds ? .takeEnds : .noTake
    }

    /// The loop changed: set, cleared, or an edge moved. A take ends
    /// there, as at a move (``movedElsewhere()``), in the loop's first
    /// pass as in any other: a take covers one stretch of one loop, so
    /// it plays back against the song where it was recorded.
    public mutating func loopChanged() -> TakeEnding {
        movedElsewhere()
    }

    /// The loop changed while the song was counted in, none of it heard
    /// yet: it counts in again from where it stands, as at a move
    /// (``movedCountingIn()``). The run's take is recorded again from the
    /// new count-in's first click, answering the new loop's first pass,
    /// which the passes heard so far fall to; any other take ends there,
    /// as ``loopChanged()`` says.
    public mutating func loopChangedCountingIn() -> MoveCountingIn {
        guard case .playing(.run(let pass)) = self else {
            return loopChanged() == .takeEnds ? .takeEnds : .noTake
        }
        self = .playing(.run(pass.countedAgain))
        return .runCountsInAgain
    }
}

extension SongPlayback {
    /// What a move or a change of the loop in the count-in does to what
    /// is recorded along.
    public enum MoveCountingIn: Equatable, Sendable {
        /// Nothing is recorded: the song counts in again from where it
        /// moved, or stands.
        case noTake
        /// The take being recorded ended: the caller stops the input and
        /// keeps what it heard of the song, none where it began in this
        /// count-in, and the song counts in again.
        case takeEnds
        /// The run's take begins again: the caller stops the input,
        /// keeping nothing, plays the song counted in from where it moved,
        /// or stands, and starts the input again; if it can't, undoes this
        /// (``runFailedToStart()``).
        case runCountsInAgain
    }
}

/// A take of a session's run (Record this run for your teacher).
extension SongPlayback {
    /// Asked for: arming while the microphone is asked for, playing or
    /// paused.
    public mutating func armTheRun() throws(Refusal) {
        switch self {
        case .paused(.off): self = .paused(.arming)
        case .playing(.waiting(.off)): self = .playing(.waiting(.arming))
        case .paused(.arming), .paused(.armed), .playing(.waiting(.arming)),
            .playing(.waiting(.armed)):
            throw .runArmed
        case .playing(.take), .playing(.run): throw .recording
        }
    }

    /// The microphone's answer for the run's take arming: armed if
    /// allowed, otherwise not asked for.
    public mutating func microphoneAnswered(allowed: Bool) throws(Refusal) {
        switch self {
        case .paused(.arming): self = .paused(allowed ? .armed : .off)
        case .playing(.waiting(.arming)): self = .playing(.waiting(allowed ? .armed : .off))
        case .paused(.off), .paused(.armed), .playing(.waiting(.off)), .playing(.waiting(.armed)),
            .playing(.take), .playing(.run):
            throw .notArming
        }
    }

    /// No longer asked for, or the microphone refused as the run starts:
    /// a take of the run arming or armed isn't made.
    public mutating func disarmTheRun() throws(Refusal) {
        switch self {
        case .paused(.arming), .paused(.armed): self = .paused(.off)
        case .playing(.waiting(.arming)), .playing(.waiting(.armed)):
            self = .playing(.waiting(.off))
        case .paused(.off), .playing(.waiting(.off)), .playing(.take), .playing(.run):
            throw .runNotArmed
        }
    }

    /// The armed take of the run starts, answering `pass`: the song plays
    /// from the top, counted in, recorded from the first click. The caller
    /// plays it and starts the input, and if the input can't start, undoes
    /// this (``runFailedToStart()``).
    public mutating func startTheRun(answering pass: RecordingAlong.Pass) throws(Refusal) {
        switch self {
        case .paused(.armed), .playing(.waiting(.armed)): self = .playing(.run(pass))
        case .paused(.off), .paused(.arming), .playing(.waiting(.off)),
            .playing(.waiting(.arming)), .playing(.take), .playing(.run):
            throw .runNotArmed
        }
    }

    /// The run's take couldn't start its input: the song pauses, and the
    /// take isn't made.
    public mutating func runFailedToStart() throws(Refusal) {
        guard case .playing(.run) = self else { throw .notRecording }
        self = .paused(.off)
    }

    /// The session marked the run: its take ends, and the song plays on.
    public mutating func runMarked() throws(Refusal) {
        guard case .playing(.run) = self else { throw .notTheRun }
        self = .playing(.waiting(.off))
    }

    /// The run's take can no longer be the run's, as another step begins
    /// or the song is set up otherwise: one arming or armed isn't made,
    /// and one recorded ends.
    public mutating func endTheRun() throws(Refusal) -> TakeEnding {
        switch self {
        case .paused(.arming), .paused(.armed):
            self = .paused(.off)
            return .noTake
        case .playing(.waiting(.arming)), .playing(.waiting(.armed)):
            self = .playing(.waiting(.off))
            return .noTake
        case .playing(.run):
            self = .playing(.waiting(.off))
            return .takeEnds
        case .paused(.off), .playing(.waiting(.off)), .playing(.take): throw .notTheRun
        }
    }
}
