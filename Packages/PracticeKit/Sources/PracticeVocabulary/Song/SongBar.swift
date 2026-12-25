/// A song's bar, the same for everyone who plays it: how many beats it
/// holds, so the click accents its first (3 for a waltz), and how many
/// clicks after the first played that accent falls, so it lands on each
/// bar's first beat (Move Accent).
public struct SongBar: Equatable, Sendable {
    /// Beats in a bar.
    public var beats: Int
    /// How many clicks after the first played the accent falls.
    public var accentOffset: Int

    /// A bar of `beats`, its accent `accentOffset` clicks after the
    /// first; four beats, accented on the first, by default.
    public init(beats: Int = 4, accentOffset: Int = 0) {
        self.beats = beats
        self.accentOffset = accentOffset
    }
}
