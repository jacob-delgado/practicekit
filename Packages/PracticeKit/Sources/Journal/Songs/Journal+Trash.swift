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
    /// When it was moved to the Trash; for one found there with no date
    /// of its move, when it was found (``arrival``).
    public let since: Date
    /// Its folder in the Trash.
    public let folder: URL
    /// How it came to be in the Trash, as the journal knows it.
    public let arrival: Arrival

    /// How a song came to be in the Trash, as the journal knows it.
    public enum Arrival: Equatable, Sendable {
        /// Moved there, at ``TrashedSong/since``: by Move to Trash, or
        /// found there by a read, on a disk that dates the move.
        case moved
        /// Found there by a read, on a disk that keeps no date of the
        /// move: ``TrashedSong/since`` is when it was found. Known while
        /// the journal stays open; once it opens again, the song reads as
        /// moved when it was found.
        case found
    }

    /// The song `id`, titled `title`, in the Trash since `since` at
    /// `folder`, come there as `arrival` says.
    public init(
        id: SongID, title: String, since: Date, folder: URL, arrival: Arrival = .moved
    ) {
        self.id = id
        self.title = title
        self.since = since
        self.folder = folder
        self.arrival = arrival
    }

    /// Of `songs`, those whose folders the Trash still holds, in order:
    /// those Put Back can bring back. One whose folder it no longer holds
    /// is history only, listed nowhere. Looks at each folder off the main
    /// actor. Throws `CancellationError` once its task is given up, as a
    /// window's list read again gives up the read before it, so the read
    /// given up shows nothing it found.
    @concurrent
    public static func stillHeld(_ songs: [TrashedSong]) async throws -> [TrashedSong] {
        var held: [TrashedSong] = []
        for song in songs {
            try Task.checkCancellation()
            if FileManager.default.fileExists(atPath: song.folder.path(percentEncoded: false)) {
                held.append(song)
            }
        }
        try Task.checkCancellation()
        return held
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
        songsFoundInTrash.remove(song)
    }

    /// Notes each song of `found` in the Trash, at the folder it holds
    /// of the song, as a move the journal never noted leaves one: a crash
    /// between the move and its note, or a folder moved there in Finder.
    /// Only a song ready and unchanged since a scan began at
    /// `scanStartedAt` that didn't find its folder: a note since, of its
    /// move or a Put Back, says where it is. Each is noted moved when its
    /// disk says it went there, kept between when the journal last knew
    /// it listed and now; on a disk that keeps no date, now, and known as
    /// found while the journal stays open (``TrashedSong/Arrival/found``).
    /// Returns the songs it noted.
    func noteFoundInTrash(
        _ found: [SongID: SongFolderInTrash], scanStartedAt: Date
    ) throws -> Set<SongID> {
        guard !found.isEmpty else { return [] }
        let records = try context.fetch(FetchDescriptor<SongRecord>()).filter {
            found[$0.songID] != nil && $0.state == .ready && $0.stateChangedAt < scanStartedAt
        }
        guard !records.isEmpty else { return [] }
        let now = Date.now
        try write {
            for record in records {
                guard let place = found[record.songID] else { continue }
                let moved = place.movedThereAt.map { min(max($0, record.stateChangedAt), now) }
                record.change(to: try record.state.trashed(to: place.folder), at: moved ?? now)
            }
        }
        for record in records {
            if found[record.songID]?.movedThereAt == nil {
                songsFoundInTrash.insert(record.songID)
            } else {
                songsFoundInTrash.remove(record.songID)
            }
        }
        return Set(records.map(\.songID))
    }

    /// Of `songs`, those the journal notes in the Trash, each at the
    /// folder it went to, whether or not the Trash still holds it: which
    /// it does is ``TrashedSong/stillHeld(_:)``'s to say, away from the
    /// main actor.
    func inTrash(_ songs: Set<SongID>) throws -> [TrashedSong] {
        try songs.compactMap { song in
            guard let record = try existingRecord(of: song),
                case .inTrash(let folder) = record.state
            else { return nil }
            return TrashedSong(
                id: song, title: record.title, since: record.stateChangedAt, folder: folder)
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
            songsBack = [song]
        }
        songsFoundInTrash.remove(song)
    }
}
