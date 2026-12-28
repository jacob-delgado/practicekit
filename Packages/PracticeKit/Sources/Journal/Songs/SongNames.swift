import Foundation
import PracticeVocabulary
import SwiftData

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

/// What a song is called, who it's by and how long it lasts, as the
/// journal keeps them.
public struct SongCredits: Equatable, Sendable {
    /// Its title: "Basket Case".
    public let title: String
    /// Who it's by, as its tags say; nil when they name no one.
    public let artist: String?
    /// How long its recording lasts, in seconds.
    public let recordingSeconds: Double
}

/// What songs are called, as the journal keeps it.
extension Journal {
    /// The titles of the songs the journal holds ready or in the Trash, by
    /// ID: how a song is named where only its folder is at hand, and how
    /// history names a song gone from the library.
    public func songTitles() throws -> [SongID: String] {
        let importing = SongRecord.State.Kind.importing.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(predicate: #Predicate { $0.stateValue != importing }))
        return Dictionary(
            records.map { ($0.songID, $0.title) }, uniquingKeysWith: { first, _ in first })
    }

    /// What each song the journal holds ready or in the Trash is called,
    /// who it's by and how long it lasts, by ID, read at once: what tells
    /// two songs of one title apart where a report names them.
    public func songCredits() throws -> [SongID: SongCredits] {
        let importing = SongRecord.State.Kind.importing.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(predicate: #Predicate { $0.stateValue != importing }))
        return Dictionary(
            records.map { record in
                let artist = record.artist?.isEmpty == false ? record.artist : nil
                let credits = SongCredits(
                    title: record.title, artist: artist, recordingSeconds: record.recordingSeconds)
                return (record.songID, credits)
            }, uniquingKeysWith: { first, _ in first })
    }

    /// Gives `song` the title `title`: a rename, which leaves its folder,
    /// named for its ID, and everything named by it as they are.
    public func setTitle(_ title: String, ofSong song: SongID) throws {
        try write {
            guard let record = try existingRecord(of: song) else { throw Failure.songUnknown }
            record.title = title
        }
    }
}
