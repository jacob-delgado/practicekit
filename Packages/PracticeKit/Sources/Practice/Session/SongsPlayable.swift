/// Which songs a session's steps play can play now, and how: those of the
/// library whose separated tracks are there, those the player couldn't
/// open, and those played with the click in place of tracks gone. The
/// session keeps it as the library changes on any screen, so a song whose
/// tracks go mid-session takes no runs, from a pedal on any screen too.
public struct SongsPlayable: Equatable, Sendable {
    /// A song played with the click in place of its tracks: the tempo the
    /// click started at, and the song's full speed, which its runs are
    /// said against.
    public struct ClickInstead: Equatable, Sendable {
        /// The tempo the click started at.
        public let bpm: Int
        /// The song's full speed.
        public let fullSpeedBPM: Int

        /// The click starting at `bpm`, for a song whose full speed is
        /// `fullSpeedBPM`.
        public init(bpm: Int, fullSpeedBPM: Int) {
            self.bpm = bpm
            self.fullSpeedBPM = fullSpeedBPM
        }
    }

    /// How a step's song plays now.
    public enum StepSong: Equatable, Sendable {
        /// The step plays no song.
        case none
        /// Its tracks are there for the player, which opened them or is
        /// opening them.
        case playable
        /// Its tracks are there, but the player couldn't open them: they
        /// can't be read, or the sound won't start.
        case couldNotOpen
        /// Its tracks are gone, and it plays with the click in their place.
        case withClick(ClickInstead)
        /// Its tracks are gone, or the song is.
        case gone

        /// Whether the step plays a song that can't play, so it takes no
        /// runs and its coach no help: not with the click in its place.
        public var cantPlay: Bool {
            switch self {
            case .couldNotOpen, .gone: true
            case .none, .playable, .withClick: false
            }
        }
    }

    private var playable: Set<String>
    private var failed: Set<String> = []
    private var clickInstead: [String: ClickInstead] = [:]

    /// The library's songs that can play as the session starts, by path.
    public init(playable: Set<String>) {
        self.playable = playable
    }

    /// The library changed: `playable` are the songs whose tracks are
    /// there now.
    public mutating func libraryChanged(playable: Set<String>) {
        self.playable = playable
    }

    /// The player opened the song at `path`.
    public mutating func playerOpened(_ path: String) {
        failed.remove(path)
    }

    /// The player couldn't open the song at `path`: it takes no runs until
    /// a player opens it.
    public mutating func playerFailed(_ path: String) {
        failed.insert(path)
    }

    /// The song at `path` plays with `click` in place of its tracks, on
    /// every step on it that counts runs while its tracks are gone.
    public mutating func playWithClick(_ path: String, _ click: ClickInstead) {
        clickInstead[path] = click
    }

    /// How a step's song, at `path` (nil for none), plays now: with the
    /// click only on a step that `countsRuns`, as Hear It is for listening.
    public func stepSong(at path: String?, countsRuns: Bool) -> StepSong {
        guard let path else { return .none }
        guard playable.contains(path) else {
            guard countsRuns, let click = clickInstead[path] else { return .gone }
            return .withClick(click)
        }
        return failed.contains(path) ? .couldNotOpen : .playable
    }
}
