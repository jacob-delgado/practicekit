import PracticeVocabulary

/// What each song is called: the title the journal keeps, which names a
/// song's practice after it has gone from the library, as it did before.
public struct SongNames: Equatable, Sendable {
    /// What a song is called whose title the journal doesn't keep.
    public static let noneKept = "A song no longer in your library"

    private let titles: [SongID: String]

    /// The names `titles` give, by song: ``Journal/songTitles()``.
    public init(_ titles: [SongID: String] = [:]) {
        self.titles = titles
    }

    /// The name of `song`: its title, or ``noneKept``.
    public subscript(song: SongID) -> String {
        titles[song] ?? Self.noneKept
    }
}
