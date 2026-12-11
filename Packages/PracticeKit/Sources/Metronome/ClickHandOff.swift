/// Which click the bar's button and ⌘K start and stop, and how the song's
/// own click and the metronome hand over to each other (docs/design.md,
/// *Bottom of every screen*). A song whose beats were found clicks on
/// them while it plays, as a steady click would fight a band that drifts;
/// the metronome clicks otherwise.
///
/// Worked out afresh from the song open and the metronome, which own
/// what clicks: an event returns the ``Change``s that carry it out, in
/// order, and the hand-off after them is read from the two again.
public enum ClickHandOff: Equatable, Sendable {
    /// No song open: the metronome, clicking or not, at its own tempo.
    case metronome(isRunning: Bool)
    /// A song open whose beats weren't found, or aren't yet: the
    /// metronome, clicking or not, which starts at the song's tempo.
    case metronomeBesideASongWithoutBeats(isRunning: Bool)
    /// A song plays on its found beats: its own click, on or off. The
    /// metronome also clicks when it was started beside it.
    case songPlaying(clickIsOn: Bool, metronomeAlsoClicks: Bool)
    /// A song with found beats, paused, and the metronome off: the bar
    /// shows the song's click, so it shows one tempo, the song's. Its
    /// click on is heard once it plays; off, Start plays a plain click at
    /// the song's tempo until then.
    case songPaused(clickIsOn: Bool)
    /// The metronome clicks over a paused song with found beats, whose own
    /// click takes over as it plays.
    case metronomeOverPausedSong(songClickIsOn: Bool)

    /// The song open, as the click sees it.
    public struct Song: Equatable, Sendable {
        /// Whether its beats were found, which its own click follows.
        public var beatsFound: Bool
        /// Whether the song plays.
        public var isPlaying: Bool
        /// Whether the song's own click is on, heard while it plays.
        public var clickIsOn: Bool

        /// A song playing or paused, its click on or off, its beats found
        /// unless `beatsFound` says not.
        public init(beatsFound: Bool = true, isPlaying: Bool, clickIsOn: Bool) {
            self.beatsFound = beatsFound
            self.isPlaying = isPlaying
            self.clickIsOn = clickIsOn
        }
    }

    /// What carries out an event, done in order by whoever owns the
    /// clicks.
    public enum Change: Equatable, Sendable {
        /// The metronome starts, at its own tempo.
        case startMetronome
        /// The metronome starts at the song's tempo: the tempo its click
        /// plays, as a plain click until the song plays and its own click
        /// takes over; with no beats found, its tempo at the speed it
        /// plays, unless the metronome's was set otherwise since
        /// (``TempoFromSong``).
        case startMetronomeAtTheSongsTempo
        /// The metronome stops.
        case stopMetronome
        /// The song's own click is turned on.
        case turnSongClickOn
        /// The song's own click is turned off.
        case turnSongClickOff
    }

    /// The hand-off with `song` open, nil when none is, and the metronome
    /// running or not.
    public init(song: Song?, metronomeIsRunning: Bool) {
        guard let song else {
            self = .metronome(isRunning: metronomeIsRunning)
            return
        }
        if !song.beatsFound {
            self = .metronomeBesideASongWithoutBeats(isRunning: metronomeIsRunning)
        } else if song.isPlaying {
            self = .songPlaying(clickIsOn: song.clickIsOn, metronomeAlsoClicks: metronomeIsRunning)
        } else if metronomeIsRunning {
            self = .metronomeOverPausedSong(songClickIsOn: song.clickIsOn)
        } else {
            self = .songPaused(clickIsOn: song.clickIsOn)
        }
    }

    /// Whether the bar's button says the click is on: Stop, rather than
    /// Start.
    public var isClicking: Bool {
        switch self {
        case .metronome(let isRunning), .metronomeBesideASongWithoutBeats(let isRunning):
            isRunning
        case .songPlaying(let clickIsOn, _), .songPaused(let clickIsOn): clickIsOn
        case .metronomeOverPausedSong: true
        }
    }

    /// Whether the bar shows the song's click and tempo, rather than the
    /// metronome's.
    public var showsTheSongsClick: Bool {
        switch self {
        case .songPlaying, .songPaused: true
        case .metronome, .metronomeBesideASongWithoutBeats, .metronomeOverPausedSong: false
        }
    }

    /// In a session step with a tempo, `stepTempoBPM`, while the click
    /// shown is off: the bar says "Click off: this step plays at 80 BPM",
    /// as its button says Start. Nil with no step tempo, or while the
    /// button says Stop.
    public func stepTempoUnheard(_ stepTempoBPM: Int?) -> Int? {
        guard let stepTempoBPM, !isClicking else { return nil }
        return stepTempoBPM
    }

    /// The bar's button, or ⌘K: the click shown starts or stops. Started
    /// beside a song without beats, or over a paused song, it is heard at
    /// once, at the song's tempo.
    /// Stopping the metronome over a paused song turns the song's click
    /// off too, so one press leaves no click on.
    public func pressed() -> [Change] {
        switch self {
        case .metronome(let isRunning):
            [isRunning ? .stopMetronome : .startMetronome]
        case .metronomeBesideASongWithoutBeats(let isRunning):
            [isRunning ? .stopMetronome : .startMetronomeAtTheSongsTempo]
        case .songPlaying(let clickIsOn, _):
            [clickIsOn ? .turnSongClickOff : .turnSongClickOn]
        case .songPaused(let clickIsOn):
            [clickIsOn ? .turnSongClickOff : .startMetronomeAtTheSongsTempo]
        case .metronomeOverPausedSong(let songClickIsOn):
            songClickIsOn ? [.turnSongClickOff, .stopMetronome] : [.stopMetronome]
        }
    }

    /// The song with found beats started playing, or its beats were found
    /// as it plays: its click takes over from a metronome running, as two
    /// clicks would fight.
    public func songStartedPlaying() -> [Change] {
        guard case .songPlaying(_, metronomeAlsoClicks: true) = self else { return [] }
        return [.stopMetronome, .turnSongClickOn]
    }
}
