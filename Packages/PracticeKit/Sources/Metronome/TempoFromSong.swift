/// The tempo a metronome started over a song without beats clicks at: the
/// song's, at the speed it plays, following that speed as it changes,
/// until the metronome's tempo changes otherwise. The speed trainer's
/// steps and a tempo the person set stay through a stop and start of the
/// click, and through a change of the song's speed.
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
        return take(songBPM)
    }

    /// The tempo to move to as the song's speed changes, the song now at
    /// `song` beats a minute and the metronome at `metronomeAt`: the
    /// song's, kept true, while the metronome still has the tempo it last
    /// took from it; nil, leaving the metronome be, once its tempo was
    /// set otherwise, or before it took the song's.
    public mutating func following(song songBPM: Double, metronomeAt current: Double) -> Double? {
        guard taken == current else { return nil }
        return take(songBPM)
    }

    /// Takes the song's tempo, `songBPM`, as the click keeps it.
    private mutating func take(_ songBPM: Double) -> Double {
        let range = MetronomeSettings.clickableTempos
        let clickable = min(max(songBPM, range.lowerBound), range.upperBound)
        taken = clickable
        return clickable
    }
}
