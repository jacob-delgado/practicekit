/// The tempo a rep marked in a session step is kept with: the click heard
/// now, or, once a song played on its beats in the step, the song's as it
/// played, kept through its pause until the rep is marked or the step
/// changes. Pausing to mark the rep brings the step's own click back, but
/// what was played to was the song.
public struct TempoHeard: Equatable, Sendable {
    /// A click heard, and whose.
    public enum Click: Equatable, Sendable {
        /// The metronome's, at `bpm`.
        case metronome(bpm: Int)
        /// The song's own, at `bpm` at its speed, as it plays on its beats
        /// in a step (``ClickHandOff/holdsTheMetronome``).
        case songPlaying(bpm: Int)
    }

    /// The click heard now.
    private var now: Click?
    /// The song's tempo as it last played in the step, since the last rep.
    private var songPlayed: Int?

    /// Nothing heard yet.
    public init() {}

    /// The click heard now; nil with none.
    public mutating func hear(_ click: Click?) {
        now = click
        if case .songPlaying(let bpm) = click { songPlayed = bpm }
    }

    /// The tempo a rep marked now is kept with; nil with no click heard.
    public var forARep: Int? {
        if let songPlayed { return songPlayed }
        return switch now {
        case .metronome(let bpm), .songPlaying(let bpm): bpm
        case nil: nil
        }
    }

    /// A rep was marked: the next is kept with the click heard from now.
    public mutating func repMarked() {
        songPlayed = nil
    }

    /// The step changed: its reps are kept with the click heard in it.
    public mutating func stepChanged() {
        songPlayed = nil
    }
}
