import Foundation
import PracticeVocabulary
import SwiftData

/// A song of the library, by its ID, which everything a person keeps about
/// the song names one way: their status, their play time, their sessions on
/// it. A record is never deleted, so a history that names a song always
/// finds it, whether or not its folder is in the library open now.
@Model
final class SongRecord {
    #Index<SongRecord>([\.id])

    /// The song's ID: the name of its folder, `Songs/<id>/`.
    var id = UUID()

    init(_ id: SongID) {
        self.id = id.uuid
    }

    /// The song's ID, as the library names its folder.
    var songID: SongID { SongID(id) }
}

extension Journal {
    /// The record of `song`, made the first time a write names it: the
    /// only way a record is inserted, so one song has one. Called inside a
    /// write.
    func record(of song: SongID) throws -> SongRecord {
        if let record = try existingRecord(of: song) { return record }
        let record = SongRecord(song)
        context.insert(record)
        return record
    }

    /// The record of `song`, nil when nothing has named it yet.
    func existingRecord(of song: SongID) throws -> SongRecord? {
        let id = song.uuid
        var descriptor = FetchDescriptor<SongRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
