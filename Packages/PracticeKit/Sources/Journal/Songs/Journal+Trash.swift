import Foundation
import PracticeVocabulary
import SwiftData

/// A song in the Trash, as its section of the library lists it: one Put
/// Back can bring back, its folder still where the Trash put it.
public struct TrashedSong: Equatable, Identifiable, Sendable {
    /// The song.
    public let id: SongID
    /// Its title, as its history names it.
    public let title: String
    /// When it was moved to the Trash.
    public let since: Date
    /// Its folder in the Trash.
    public let folder: URL

    /// The song `id`, titled `title`, in the Trash since `since` at
    /// `folder`.
    public init(id: SongID, title: String, since: Date, folder: URL) {
        self.id = id
        self.title = title
        self.since = since
        self.folder = folder
    }

    /// Of `songs`, those whose folders the Trash still holds, in order:
    /// those Put Back can bring back. One whose folder it no longer holds
    /// is history only, listed nowhere. Looks at each folder off the main
    /// actor.
    @concurrent
    public static func stillHeld(_ songs: [TrashedSong]) async -> [TrashedSong] {
        songs.filter {
            FileManager.default.fileExists(atPath: $0.folder.path(percentEncoded: false))
        }
    }
}

/// A song's folder moved to the Trash and put back: each noted after the
/// folder moved, its history kept throughout.
extension Journal {
    /// Notes that `song`'s folder went to the Trash, to `folder`, at
    /// `date`: the song leaves the library's list, its history stays.
    /// Throws ``Failure/songUnknown`` for a song not listed.
    public func moveToTrash(_ song: SongID, to folder: URL, at date: Date = .now) throws {
        try write {
            guard let record = try existingRecord(of: song) else { throw Failure.songUnknown }
            record.change(to: try record.state.trashed(to: folder), at: date)
        }
    }

    /// Notes that `song`'s folder is back in the library at `date`: it is
    /// listed again. Throws ``Failure/songNotInTrash`` for a song not in
    /// the Trash, and ``Failure/songUnknown`` for one the journal has no
    /// record of.
    public func putBack(_ song: SongID, at date: Date = .now) throws {
        try write {
            guard let record = try existingRecord(of: song) else { throw Failure.songUnknown }
            record.change(to: try record.state.putBack(), at: date)
        }
    }

    /// The songs moved to the Trash and not put back, the newest first,
    /// whether or not the Trash still holds their folders: which it does
    /// is ``TrashedSong/stillHeld(_:)``'s to say, away from the journal's
    /// actor.
    public func songsInTrash() throws -> [TrashedSong] {
        let inTrash = SongRecord.State.Kind.inTrash.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(
                predicate: #Predicate { $0.stateValue == inTrash },
                sortBy: [SortDescriptor(\.stateChangedAt, order: .reverse)]))
        return records.compactMap { record in
            guard case .inTrash(let folder) = record.state else { return nil }
            return TrashedSong(
                id: record.songID, title: record.title, since: record.stateChangedAt,
                folder: folder)
        }
    }
}
