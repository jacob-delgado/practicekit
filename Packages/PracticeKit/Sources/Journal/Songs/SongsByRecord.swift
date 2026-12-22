import Foundation
import PracticeVocabulary
import SwiftData

/// Songs by their records' identities, the records read many to a fetch:
/// reading a song off a session or a step faults its record alone, a
/// fetch a song, where a long read's context of its own meets hundreds.
struct SongsByRecord {
    /// A song as its record keeps it now.
    struct Song {
        /// Its identity.
        let id: SongID
        /// Its tempo, which its reps' speeds read against.
        let tempo: SongTempo
    }

    private var songs: [PersistentIdentifier: Song] = [:]

    /// Reads, in one fetch from `context`, the songs of `records` not
    /// read yet.
    mutating func read(
        _ records: some Sequence<PersistentIdentifier>, in context: ModelContext
    ) throws {
        let wanted = Array(Set(records).subtracting(songs.keys))
        guard !wanted.isEmpty else { return }
        let descriptor = FetchDescriptor<SongRecord>(
            predicate: #Predicate { wanted.contains($0.persistentModelID) })
        for record in try context.fetch(descriptor) {
            songs[record.persistentModelID] = Song(id: record.songID, tempo: record.tempo)
        }
    }

    /// The song of `record`: as read, or for one not read, its own.
    subscript(_ record: SongRecord?) -> Song? {
        guard let record else { return nil }
        return songs[record.persistentModelID] ?? Song(id: record.songID, tempo: record.tempo)
    }
}
