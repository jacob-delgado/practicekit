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

    /// Imports `songs`, as a library's songs are: each begun and finished,
    /// so history may name it.
    func know(_ songs: SongID...) throws {
        try know(songs)
    }

    private func know(_ songs: [SongID]) throws {
        for song in songs {
            try begin(
                FoundSong(id: song, title: "A song", recordingSeconds: 180, stemsID: UUID()))
            try finish(song)
        }
    }
}
