/// The loop a session sets over a part of the song: from a bar before it
/// to a bar after, within the song, so the run comes into the part as it
/// does in the song. A part that starts within a bar of the song's start,
/// as an Intro does, is looped from the start, which has no bar before.
public struct PartLoop: Equatable, Sendable {
    /// Where the loop starts and ends in the song, in seconds.
    public let seconds: ClosedRange<Double>

    /// The loop over `part`, with bars of `barSeconds`, in a song of
    /// `songSeconds` (nil until known).
    public init(over part: SongFocus.Part, barSeconds: Double, songSeconds: Double?) {
        let start = max(0, part.seconds.lowerBound - barSeconds)
        let end = part.seconds.upperBound + barSeconds
        seconds = start...(songSeconds.map { $0 > 0 ? min(end, $0) : end } ?? end)
    }

    /// Whether it starts at the song's start, with no bar before the part.
    public var startsAtTheSongsStart: Bool { seconds.lowerBound == 0 }

    /// Where the loop comes into the part: "from the start", or "from the
    /// bar before".
    public var from: String {
        startsAtTheSongsStart ? "from the start" : "from the bar before"
    }
}
