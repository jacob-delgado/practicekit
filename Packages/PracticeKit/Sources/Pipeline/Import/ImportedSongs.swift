import Foundation
import PracticeVocabulary

/// What the journal keeps of the library's songs, as import reads and
/// writes it: Pipeline doesn't depend on the journal, so the app gives
/// import this. A new song is begun before its folder moves into the
/// library, and finished once it has, so a song listed always has its
/// details. On the main actor, as the journal is: import's work off it
/// awaits each call.
@MainActor
public protocol ImportedSongs: Sendable {
    /// The facts of the songs among `songs` the journal holds ready, by
    /// ID: one not there is still importing, or unknown.
    func facts(of songs: Set<SongID>) throws -> [SongID: SongFacts]

    /// Begins the import of a new song, `found`, before its folder moves
    /// into the library.
    func begin(_ found: FoundSong) throws

    /// Ends the import of `song`, its folder in the library: it is listed.
    /// A song already finished, as a scan found its folder first, stays so.
    func finish(_ song: SongID) throws

    /// Forgets `song` if its import never finished: as an import's
    /// working folder is settled with the song's folder still in it,
    /// never moved into the library. A song ready is left as it is.
    /// Async, so a test holds a settling import at an `await`, never
    /// blocking the main actor.
    func abandon(_ song: SongID) async throws

    /// Keeps what an import of a song the library has found, `found`: its
    /// new tracks, which play from now on, and its recording's facts.
    func updateFound(_ found: FoundSong) throws
}
