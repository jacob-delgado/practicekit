import Foundation

/// A song's tab, as the journal keeps it for everyone: which file it is,
/// by its identity, and how it lies over the recording. The file itself
/// sits beside the song, named for the identity, `tab-<id>.<ext>`, so a
/// tab imported in place of another never shares its name.
public struct AdoptedTab: Hashable, Sendable {
    /// The tab's identity, which names its file.
    public var id: UUID
    /// Where bar 1 starts in the recording, in seconds.
    public var startSeconds: Double
    /// The song's beats to each of the tab's quarter notes: 1, or 2 when
    /// the beats found run twice as fast, 0.5 when half as fast.
    public var beatsPerQuarter: Double

    /// The tab `id`, bar 1 at `startSeconds`, `beatsPerQuarter` of the
    /// song's beats to each quarter note.
    public init(id: UUID = UUID(), startSeconds: Double = 0, beatsPerQuarter: Double = 1) {
        self.id = id
        self.startSeconds = startSeconds
        self.beatsPerQuarter = beatsPerQuarter
    }
}
