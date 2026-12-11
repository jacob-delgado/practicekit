/// The tempo a metronome started over a song without beats clicks at: the
/// song's, at the speed it plays, until the metronome's tempo changes
/// otherwise. The speed trainer's steps and a tempo the person set stay
/// through a stop and start of the click.
public struct TempoFromSong: Equatable, Sendable {
    /// The song's tempo the metronome last took; nil before it took one.
    private var taken: Double?

    /// A metronome that hasn't taken the song's tempo yet.
    public init() {}

    /// The tempo to start at, the metronome being at `metronomeAt` beats a
    /// minute and the song at `forSong`: the song's, kept true however
    /// slow or fast it plays (``MetronomeSettings/spacing``), while the
    /// metronome still has the tempo it last took from it.
    public mutating func tempo(forSong songBPM: Double, metronomeAt current: Double) -> Double {
        guard taken.map({ $0 == current }) ?? true else { return current }
        let range = MetronomeSettings.clickableTempos
        let clickable = min(max(songBPM, range.lowerBound), range.upperBound)
        taken = clickable
        return clickable
    }
}
