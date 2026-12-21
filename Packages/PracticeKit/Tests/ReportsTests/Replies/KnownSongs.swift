import Foundation
import Journal
import PracticeVocabulary

extension Journal {
    /// A journal kept in memory that knows `songs`, as their imports
    /// leave them, each found at ``KnownSong/tempoBPM``.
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
        try begin(
            FoundSong(
                id: song, title: title, recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: KnownSong.tempoBPM))
        try finish(song)
    }

    /// Keeps `song` at `fullSpeedBPM`, as a person confirms it, or with
    /// no tempo (nil), as an import that found none leaves it.
    func keep(_ song: SongID, titled title: String, atFullSpeed fullSpeedBPM: Int?) throws {
        guard let fullSpeedBPM else {
            return try updateFound(
                FoundSong(id: song, title: title, recordingSeconds: 180, stemsID: UUID()))
        }
        try confirmTempo(Double(fullSpeedBPM), ofSong: song)
    }

    private func know(_ songs: [SongID]) throws {
        for song in songs { try know(song, titled: "A song") }
    }
}

/// What a song the journal knows here was found at, so a run's speed
/// reads as the BPM a test gives it.
enum KnownSong {
    /// The tempo found, in BPM.
    static let tempoBPM = 100.0
}

extension RepTempo {
    /// A song's run read as `bpm` on a song known here
    /// (``KnownSong/tempoBPM``); unmeasured when nil.
    static func song(atBPM bpm: Int?) -> RepTempo {
        bpm.map { .song(speed: Double($0) / KnownSong.tempoBPM) } ?? .unmeasured
    }
}
