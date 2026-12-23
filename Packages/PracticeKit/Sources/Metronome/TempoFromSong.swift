/// The tempo a metronome started over a song without beats clicks at: the
/// song's, at the speed it plays, following that speed as it changes,
/// until the metronome's tempo changes otherwise. The speed trainer's
/// steps and a tempo the person set stay through a stop and start of the
/// click, and through a change of the song's speed. One for the
/// metronome, keyed on the song it took the tempo from, so another
/// song's speed never moves it, though it plays at the same tempo.
public struct TempoFromSong<Song: Hashable & Sendable>: Equatable, Sendable {
    /// The song's tempo the metronome last took, and whose it was.
    private struct Taken: Equatable, Sendable {
        let song: Song
        let bpm: Double
    }

    /// Nil before the metronome took a song's tempo.
    private var taken: Taken?

    /// A metronome that hasn't taken a song's tempo yet.
    public init() {}

    /// The tempo to start at beside `song`, playing at `songBPM` beats a
    /// minute, the metronome being at `current`: the song's, kept true
    /// however slow or fast it plays (``MetronomeSettings/spacing``),
    /// unless the metronome's tempo was set otherwise since it last took
    /// this song's.
    public mutating func tempo(
        for song: Song, playingAt songBPM: Double, metronomeAt current: Double
    ) -> Double {
        guard taken.map({ $0.song != song || $0.bpm == current }) ?? true else { return current }
        return take(songBPM, of: song)
    }

    /// The tempo to move to as `song`'s speed changes, the song now at
    /// `songBPM` beats a minute and the metronome at `current`: the
    /// song's, kept true, while the metronome still has the tempo it last
    /// took from it; nil, leaving the metronome be, once its tempo was
    /// set otherwise, or before it took this song's.
    public mutating func following(
        _ song: Song, playingAt songBPM: Double, metronomeAt current: Double
    ) -> Double? {
        guard isFollowing(song, metronomeAt: current) else { return nil }
        return take(songBPM, of: song)
    }

    /// Whether the metronome, at `current` beats a minute, follows
    /// `song`'s speed: it still has the tempo it last took, from that
    /// song. Over once its tempo is set otherwise, or another song's
    /// taken.
    public func isFollowing(_ song: Song, metronomeAt current: Double) -> Bool {
        taken == Taken(song: song, bpm: current)
    }

    /// Takes `song`'s tempo, `songBPM`, as the click keeps it.
    private mutating func take(_ songBPM: Double, of song: Song) -> Double {
        let range = MetronomeSettings.clickableTempos
        let clickable = min(max(songBPM, range.lowerBound), range.upperBound)
        taken = Taken(song: song, bpm: clickable)
        return clickable
    }
}
