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

    /// The loop over `part`, with bars of `barSeconds`, in a song of
    /// `songSeconds` (nil until known). A part marked past the song's end
    /// (stems separated again from a shorter file) loops nothing past it.
    public init(over part: SongFocus.Part, barSeconds: Double, songSeconds: Double?) {
        self.part = part
        let partStart = part.seconds.lowerBound
        let start = max(0, partStart - barSeconds)
        let end = part.seconds.upperBound + barSeconds
        let songEnd = songSeconds.map { $0 > 0 ? min(end, $0) : end } ?? end
        seconds = start...max(start, songEnd)
        // A part exactly a bar in has that whole bar before it; the
        // allowance is for a start read back from a file.
        comesIn =
            partStart <= 0
            ? .atTheSongsStart
            : partStart < barSeconds - 0.001 ? .fromTheSongsStart : .fromTheBarBefore
    }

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
