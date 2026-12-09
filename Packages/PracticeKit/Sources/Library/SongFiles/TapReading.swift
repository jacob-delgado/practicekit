/// What a tempo tapped along with a song says against what Song Tempo
/// lists: the tempo there is, a correction offered, or neither, so the
/// sheet can choose what the taps agree with rather than list a near
/// twin of it.
public enum TapReading: Equatable, Sendable {
    /// Near the song's full speed: the tempo there is looks right.
    case matchesTempo
    /// Near the tempo a correction offered gives.
    case matches(TempoCorrection)
    /// Close to a tempo listed, the full speed when nil, but not on it: a
    /// rushed or dragged tap of it, most likely, at `bpm` in whole BPM at
    /// full speed.
    case near(TempoCorrection?, bpm: Int)
    /// A song's tempo nothing listed is near, in whole BPM at full speed.
    case differs(bpm: Int)
    /// Faster than a song's beat (``TempoCorrection/songTempos``): eighth
    /// notes, say.
    case tooFast
    /// Slower than a song's beat.
    case tooSlow
}
