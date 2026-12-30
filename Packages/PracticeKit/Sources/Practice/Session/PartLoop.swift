/// The loop a session sets over a part of the song: from a bar before it
/// to a bar after, within the song, so the run comes into the part as it
/// does in the song. A part that starts within a bar of the song's start,
/// as an Intro does, is looped from the song's start.
public struct PartLoop: Equatable, Sendable {
    /// Where a run over the loop comes into the part.
    public enum ComesIn: Equatable, Sendable {
        /// The part starts the song: nothing before it.
        case atTheSongsStart
        /// Less than a bar before it, from the song's start.
        case fromTheSongsStart
        /// A whole bar before it.
        case fromTheBarBefore
    }

    /// A bar of 4/4 at 120 BPM, in seconds: for a song whose bars aren't
    /// known yet.
    public static let typicalBarSeconds = 2.0

    /// The part it loops.
    public let part: SongFocus.Part
    /// Where the loop starts and ends in the song, in seconds.
    public let seconds: ClosedRange<Double>
    /// Where a run over it comes into the part.
    public let comesIn: ComesIn

    /// The loop over `part`, with bars of `barSeconds` before and after
    /// it, in a song of `songSeconds` (nil until known).
    public init(over part: SongFocus.Part, barSeconds: Double, songSeconds: Double?) {
        self.init(
            over: part, barBefore: barSeconds, barAfter: barSeconds, songSeconds: songSeconds)
    }

    /// The loop over `part`, from `barBefore` seconds before it, the bar
    /// before as long as it lasts there, to `barAfter` after it, in a song
    /// of `songSeconds` (nil until known). A part marked past the song's
    /// end (stems separated again from a shorter file) loops nothing past
    /// it.
    public init(
        over part: SongFocus.Part, barBefore: Double, barAfter: Double, songSeconds: Double?
    ) {
        self.part = part
        let partStart = part.seconds.lowerBound
        let start = max(0, partStart - barBefore)
        let end = part.seconds.upperBound + barAfter
        let songEnd = songSeconds.map { $0 > 0 ? min(end, $0) : end } ?? end
        seconds = start...max(start, songEnd)
        // A part exactly a bar in has that whole bar before it.
        comesIn =
            partStart <= Self.barGrain
            ? .atTheSongsStart
            : partStart < barBefore - Self.barGrain ? .fromTheSongsStart : .fromTheBarBefore
    }

    /// How far a bar measured from the beats found, or a part's start, may
    /// be off, in seconds: each beat falls on the beat finder's grain,
    /// about 6 ms, so a bar is good to about a hundredth of a second. This
    /// allows a few, still under a 32nd note at the tempos songs are
    /// played, and a start read back from a file.
    private static let barGrain = 0.03

    /// Where a run over it comes into the part, said: "from the start",
    /// "from the song's start", or "from the bar before".
    public var comesInSaid: String {
        switch comesIn {
        case .atTheSongsStart: "from the start"
        case .fromTheSongsStart: "from the song's start"
        case .fromTheBarBefore: "from the bar before"
        }
    }
}
