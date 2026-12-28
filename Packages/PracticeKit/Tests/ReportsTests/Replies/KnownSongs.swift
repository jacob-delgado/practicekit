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

    /// Imports `song` titled `title`, the name the journal keeps of it,
    /// by `artist`, as its tags say, or none, `seconds` long.
    func know(
        _ song: SongID, titled title: String, by artist: String? = nil,
        lasting seconds: Double = 180
    ) throws {
        try begin(
            FoundSong(
                id: song, title: title, artist: artist, recordingSeconds: seconds,
                stemsID: UUID(), foundTempoBPM: KnownSong.tempoBPM))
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

    /// Adds a section called `name` to `song`, ten seconds from the end of
    /// its last, and returns its identity, as history names it.
    @discardableResult
    func section(_ name: String, of song: SongID) throws -> SectionID {
        let start = try sections(of: song).all.last?.end ?? 0
        return try section(SongSection(name: name, start: start, end: start + 10), of: song)
    }

    /// Adds `section` to `song`, and returns its identity, as history
    /// names it.
    @discardableResult
    func section(_ section: SongSection, of song: SongID) throws -> SectionID {
        var sections = try sections(of: song)
        sections.add(section)
        try setSections(sections, of: song)
        return section.id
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
