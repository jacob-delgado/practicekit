/// Which click the bar's button, ⌘K and the Metronome window start and
/// stop, and how the song's own click and the metronome hand over to each
/// other (docs/design.md, *Bottom of every screen*). A song whose beats
/// were found clicks on them, as a steady click would fight a band that
/// drifts: while it plays, and while it is paused, played on in its own
/// callback from where it stands. The metronome clicks otherwise, and at
/// a session step's own tempo, except while a song plays on its beats.
///
/// Worked out afresh from what owns the clicks (the song open, the
/// metronome, and the step's tempo, ``StepTime``): an event returns the
/// ``Change``s that carry it out, in order, and the hand-off after them is
/// read from those again. The song's own click is held silent while the
/// metronome clicks (``holdsTheSongsOwnClick``), and the metronome while
/// a song plays on its beats in a step (``holdsTheMetronome``), so two
/// are never heard, and the button says Stop whenever a click is heard.
public enum ClickHandOff: Equatable, Sendable {
    /// No song open and no step tempo: the metronome, clicking or not, at
    /// its own tempo.
    case metronome(isRunning: Bool)
    /// A session step with a tempo of its own, a scale's or a warm-up's:
    /// the metronome, which starts at the step's `bpm`, while no song
    /// plays on its found beats. A song open is held without its own
    /// click meanwhile, which the step never changes.
    case stepsClick(bpm: Int, isRunning: Bool)
    /// A song open whose beats weren't found, or aren't yet: the
    /// metronome, clicking or not, which starts at the song's tempo.
    case metronomeBesideASongWithoutBeats(isRunning: Bool)
    /// A song plays on its found beats, the metronome off: its own click,
    /// on or off.
    case songPlaying(clickIsOn: Bool)
    /// A song with found beats is paused, the metronome off: its own
    /// click off, on for when it plays, or played on from where it stands.
    case songPaused(PausedClick)
    /// The metronome runs beside a song with found beats: started before
    /// the song opened, or before its beats were found. It is the click,
    /// the song's own held silent, until the song's takes over as it plays
    /// (``songStartedPlaying()``).
    case metronomeBesideASongWithBeats
    /// A song plays on its found beats in a session step with a tempo of
    /// its own, `bpm`: the song's own click, on or off, is heard, and the
    /// step's, the metronome, running or not, is held silent until the
    /// song pauses.
    case songPlayingInAStep(bpm: Int, clickIsOn: Bool, stepClickIsOn: Bool)

    /// A paused song's own click.
    public enum PausedClick: Equatable, Sendable {
        /// Off.
        case off
        /// On, heard once the song plays.
        case waitsForPlay
        /// Played on from where the song stands, in the song's callback;
        /// the song's own carries on from it at Play.
        case playsOn
    }

    /// The song open, as the click sees it.
    public struct Song: Equatable, Sendable {
        /// Whether its beats were found, which its own click follows.
        public var beatsFound: Bool
        /// Whether the song plays.
        public var isPlaying: Bool
        /// Its own click.
        public var click: Click

        /// A song's own click as the song has it.
        public enum Click: Equatable, Sendable {
            /// Off.
            case off
            /// On, heard while it plays.
            case on
            /// On, and played on while the song is paused.
            case playsOnWhilePaused
        }

        /// A song whose beats were found or not, playing or paused, with
        /// its own click as `click`.
        public init(beatsFound: Bool, isPlaying: Bool, click: Click) {
            self.beatsFound = beatsFound
            self.isPlaying = isPlaying
            self.click = click
        }
    }

    /// What carries out an event, done in order by whoever owns the
    /// clicks. Every change of the song's own click and the metronome
    /// goes through here, so both are changed together or neither.
    public enum Change: Equatable, Sendable {
        /// The metronome starts, at its own tempo.
        case startMetronome
        /// The metronome starts at the song's tempo: with no beats found,
        /// its tempo at the speed it plays, unless the metronome's was set
        /// otherwise since (``TempoFromSong``).
        case startMetronomeAtTheSongsTempo
        /// The metronome starts at the tempo of the session's step.
        case startMetronomeAtTheStepsTempo(bpm: Int)
        /// The metronome stops.
        case stopMetronome
        /// The song's own click is turned on.
        case turnSongClickOn
        /// The song's own click is turned off.
        case turnSongClickOff
        /// The song's own click plays on while the song is paused.
        case playSongClickWhilePaused
        /// The song's own click stops playing on while the song is paused;
        /// it stays on for when it plays.
        case stopSongClickWhilePaused
    }

    /// Which click a session step started, so its end stops that one and
    /// no other.
    public enum StepClick: Equatable, Sendable {
        /// None: a click was on already.
        case none
        /// The metronome, at the step's tempo.
        case metronome
    }

    /// What a step beginning does: its changes, and which click it
    /// started.
    public struct StepStart: Equatable, Sendable {
        /// The changes that carry it out.
        public let changes: [Change]
        /// The click the step started, for its end.
        public let started: StepClick
    }

    /// The hand-off with `song` open, nil when none is, the metronome
    /// running or not, and the session's step at `stepTempoBPM`, if it has
    /// a tempo of its own.
    public init(song: Song?, metronomeIsRunning: Bool, stepTempoBPM: Int? = nil) {
        if let stepTempoBPM, let song, song.beatsFound, song.isPlaying {
            self = .songPlayingInAStep(
                bpm: stepTempoBPM, clickIsOn: song.click != .off, stepClickIsOn: metronomeIsRunning)
        } else if let stepTempoBPM {
            self = .stepsClick(bpm: stepTempoBPM, isRunning: metronomeIsRunning)
        } else if let song {
            self = Self.besides(song, metronomeIsRunning: metronomeIsRunning)
        } else {
            self = .metronome(isRunning: metronomeIsRunning)
        }
    }

    private static func besides(_ song: Song, metronomeIsRunning: Bool) -> Self {
        guard song.beatsFound else {
            return .metronomeBesideASongWithoutBeats(isRunning: metronomeIsRunning)
        }
        guard !metronomeIsRunning else { return .metronomeBesideASongWithBeats }
        if song.isPlaying { return .songPlaying(clickIsOn: song.click != .off) }
        return switch song.click {
        case .off: .songPaused(.off)
        case .on: .songPaused(.waitsForPlay)
        case .playsOnWhilePaused: .songPaused(.playsOn)
        }
    }

    /// Whether the bar's button says the click is on: Stop, rather than
    /// Start. True whenever a click is heard, and only then.
    public var isClicking: Bool {
        switch self {
        case .metronome(let isRunning), .stepsClick(_, let isRunning),
            .metronomeBesideASongWithoutBeats(let isRunning):
            isRunning
        case .songPlaying(let clickIsOn), .songPlayingInAStep(_, let clickIsOn, _): clickIsOn
        case .songPaused(let click): click == .playsOn
        case .metronomeBesideASongWithBeats: true
        }
    }

    /// Whether the song's own click is held silent, as it is set and
    /// unsaved: while the metronome clicks, the click there is then, and
    /// through a step with a tempo of its own, whose click it is. So the
    /// two are never heard at once, whatever starts the metronome.
    public var holdsTheSongsOwnClick: Bool {
        switch self {
        case .stepsClick, .metronomeBesideASongWithBeats: true
        case .metronome(let isRunning), .metronomeBesideASongWithoutBeats(let isRunning):
            isRunning
        case .songPlaying, .songPaused, .songPlayingInAStep: false
        }
    }

    /// Whether the metronome is held silent, running or not, as the song
    /// plays on its beats in a step (``songPlayingInAStep(bpm:clickIsOn:stepClickIsOn:)``).
    public var holdsTheMetronome: Bool {
        if case .songPlayingInAStep = self { true } else { false }
    }

    /// The step's tempo while the song plays in it, its click the song's:
    /// the bar says both. Nil otherwise.
    public var stepTempoBesideTheSong: Int? {
        guard case .songPlayingInAStep(let bpm, _, _) = self else { return nil }
        return bpm
    }

    /// Whether the bar and the Metronome window show the song's click and
    /// tempo, rather than the metronome's; −, + and Tap don't change it,
    /// as the song's speed sets it.
    public var showsTheSongsClick: Bool {
        switch self {
        case .songPlaying, .songPaused, .songPlayingInAStep: true
        case .metronome, .stepsClick, .metronomeBesideASongWithoutBeats,
            .metronomeBesideASongWithBeats:
            false
        }
    }

    /// In a step with a tempo of its own whose click is off, its tempo:
    /// the bar says "Click off: this step plays at 80 BPM", as its button
    /// says Start. Nil otherwise.
    public var stepTempoUnheard: Int? {
        guard case .stepsClick(let bpm, isRunning: false) = self else { return nil }
        return bpm
    }

    /// The bar's button, ⌘K, or the Metronome window's Start or Stop: the
    /// click shown starts or stops. Started beside a song without beats
    /// it is heard at once, at the song's tempo, and in a step with a
    /// tempo at the step's. Over a paused song it is the song's own,
    /// played on from where it stands, which carries on as it plays;
    /// stopped, the song's click goes off, so one press leaves no click.
    /// As a song plays in a step, both the song's click and the step's
    /// for when it pauses, so one press leaves one click or none.
    public func pressed() -> [Change] {
        switch self {
        case .metronome(let isRunning):
            [isRunning ? .stopMetronome : .startMetronome]
        case .stepsClick(let bpm, let isRunning):
            [isRunning ? .stopMetronome : .startMetronomeAtTheStepsTempo(bpm: bpm)]
        case .metronomeBesideASongWithoutBeats(let isRunning):
            [isRunning ? .stopMetronome : .startMetronomeAtTheSongsTempo]
        case .songPlaying(let clickIsOn):
            [clickIsOn ? .turnSongClickOff : .turnSongClickOn]
        case .songPaused(.off): [.turnSongClickOn, .playSongClickWhilePaused]
        case .songPaused(.waitsForPlay): [.playSongClickWhilePaused]
        case .songPaused(.playsOn): [.stopSongClickWhilePaused, .turnSongClickOff]
        case .metronomeBesideASongWithBeats: [.stopMetronome]
        case .songPlayingInAStep(let bpm, let clickIsOn, _):
            clickIsOn
                ? [.turnSongClickOff, .stopMetronome]
                : [.turnSongClickOn, .startMetronomeAtTheStepsTempo(bpm: bpm)]
        }
    }

    /// Whether the metronome clicks, whichever click the bar shows.
    private var metronomeIsRunning: Bool {
        switch self {
        case .metronome(let isRunning), .stepsClick(_, let isRunning),
            .metronomeBesideASongWithoutBeats(let isRunning):
            isRunning
        case .songPlaying, .songPaused: false
        case .metronomeBesideASongWithBeats: true
        case .songPlayingInAStep(_, _, let stepClickIsOn): stepClickIsOn
        }
    }

    /// The song's own click turned on or off where the song shows it (the
    /// player's click switch, or Song Tempo letting it be heard). Going on
    /// beside the metronome over found beats, it takes over from it;
    /// beside a step's click or a song's without beats, it waits, unheard.
    /// Going off, it stops playing on while paused too. Never heard beside
    /// another.
    public func songClickSet(on: Bool) -> [Change] {
        switch self {
        case .metronomeBesideASongWithBeats where on: [.stopMetronome, .turnSongClickOn]
        case .songPaused(.playsOn) where !on: [.stopSongClickWhilePaused, .turnSongClickOff]
        default: [on ? .turnSongClickOn : .turnSongClickOff]
        }
    }

    /// A session step with a tempo of its own began: the metronome starts
    /// at its tempo, unless a click is on already, held silent while a
    /// song plays on its beats. Says which click it started, for
    /// ``stepEnded(started:)``.
    public func stepBegan() -> StepStart {
        switch self {
        case .stepsClick(let bpm, isRunning: false),
            .songPlayingInAStep(let bpm, _, stepClickIsOn: false):
            StepStart(changes: [.startMetronomeAtTheStepsTempo(bpm: bpm)], started: .metronome)
        default: StepStart(changes: [], started: .none)
        }
    }

    /// The step that started `started` ended: that click stops, never one
    /// the person started themselves.
    public func stepEnded(started: StepClick) -> [Change] {
        started == .metronome && metronomeIsRunning ? [.stopMetronome] : []
    }

    /// A sound that clicks the beat itself gives back the click it
    /// borrowed: the song's own while a song with found beats is open,
    /// played on if it is paused, never the metronome beside it, and in a
    /// step the step's as well, for when it pauses; otherwise the
    /// metronome. A click on already stays as it is.
    public func clickAskedFor() -> [Change] {
        switch self {
        case .songPlaying(let clickIsOn): clickIsOn ? [] : [.turnSongClickOn]
        case .songPaused(.off): [.turnSongClickOn, .playSongClickWhilePaused]
        case .songPaused(.waitsForPlay): [.playSongClickWhilePaused]
        case .songPaused(.playsOn), .metronomeBesideASongWithBeats: []
        case .stepsClick(let bpm, let isRunning):
            isRunning ? [] : [.startMetronomeAtTheStepsTempo(bpm: bpm)]
        case .metronome(let isRunning), .metronomeBesideASongWithoutBeats(let isRunning):
            isRunning ? [] : [.startMetronome]
        case .songPlayingInAStep(let bpm, let clickIsOn, let stepClickIsOn):
            (clickIsOn ? [] : [.turnSongClickOn])
                + (stepClickIsOn ? [] : [.startMetronomeAtTheStepsTempo(bpm: bpm)])
        }
    }

    /// A song with found beats started playing, or its beats were found
    /// as it plays, beside a metronome running: the song's click takes
    /// over, as two clicks would fight. Asked in the same call as Play,
    /// before the song is heard, so the metronome stops as it starts and
    /// the click never switches a beat or more into it. A step's click
    /// with a tempo of its own keeps on.
    public func songStartedPlaying() -> [Change] {
        guard case .metronomeBesideASongWithBeats = self else { return [] }
        return [.stopMetronome, .turnSongClickOn]
    }
}
