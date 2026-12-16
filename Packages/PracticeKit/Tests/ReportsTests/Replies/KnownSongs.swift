import Foundation
import Journal
import PracticeVocabulary

extension Journal {
    /// A journal kept in memory that knows `songs`, as their imports
    /// leave them.
    static func inMemory(knowing songs: SongID...) throws -> Journal {
        let journal = try Journal(storage: .inMemory)
        try journal.know(songs)
        return journal
    }

    /// A journal kept in memory that knows each song of `titles` by its
    /// title, as their imports leave them.
    static func inMemory(knowing titles: [SongID: String]) throws -> Journal {
        let journal = try Journal(storage: .inMemory)
        for (song, title) in titles { try journal.know(song, titled: title) }
        return journal
    }

    /// Imports `songs`, as a library's songs are: each begun and finished,
    /// so history may name it.
    func know(_ songs: SongID...) throws {
        try know(songs)
    }

    /// Imports `song` titled `title`, the name the journal keeps of it.
    func know(_ song: SongID, titled title: String) throws {
        try begin(FoundSong(id: song, title: title, recordingSeconds: 180, stemsID: UUID()))
        try finish(song)
    }

    private func know(_ songs: [SongID]) throws {
        for song in songs { try know(song, titled: "A song") }
    }
}
