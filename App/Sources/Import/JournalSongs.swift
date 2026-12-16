import Journal
import Pipeline
import PracticeVocabulary

/// The songs a window imports, kept by the journal the window was built
/// on: each open of the journal builds the windows afresh. An import whose
/// journal closes meanwhile fails at its next write, refused as closed;
/// a song whose folder it had moved in is finished by the next open's
/// first listing (``Journal/syncSongs(_:scanStartedAt:)``).
@MainActor
struct JournalSongs: ImportedSongs {
    let journal: Journal

    func facts(of songs: Set<SongID>) throws -> [SongID: SongFacts] {
        try journal.songs(withIDs: songs)
    }

    func begin(_ found: FoundSong) throws {
        try journal.begin(found)
    }

    func finish(_ song: SongID) throws {
        try journal.finish(song)
    }

    func abandon(_ song: SongID) throws {
        try journal.abandon(song)
    }

    func updateFound(_ found: FoundSong) throws {
        try journal.updateFound(found)
    }
}
