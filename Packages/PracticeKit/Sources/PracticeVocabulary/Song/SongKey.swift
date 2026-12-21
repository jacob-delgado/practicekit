import Theory

/// A song's key, the same for everyone who practices it: the key heard in
/// its sound, major or minor, and the home and mode a person chose, when
/// one has. Theory and Cards list the songs by it.
public struct SongKey: Hashable, Sendable {
    /// The key heard in the song's sound, major or minor.
    public var heard: ModalScale?
    /// The home and mode a person chose.
    public var chosen: ModalScale?

    /// A key heard as `heard`, and chosen as `chosen`.
    public init(heard: ModalScale? = nil, chosen: ModalScale? = nil) {
        self.heard = heard
        self.chosen = chosen
    }

    /// The key the person chose, or else the likeliest from the song's
    /// chords and the key heard: the chords `typed` for the drill, or
    /// those `found` in the song when none are typed.
    public func likely(typed: [Chord], found: [Chord]) -> ModalScale? {
        chosen ?? ModalScale.likely(for: typed.isEmpty ? found : typed, heard: heard)
    }
}
