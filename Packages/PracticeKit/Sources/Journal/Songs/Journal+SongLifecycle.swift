import Foundation
import PracticeVocabulary
import SwiftData

/// A song's way into the library: its import begun, finished or
/// abandoned, imported again, found by a scan, or added again
/// (``SongRecord/State``). The Trash is ``moveToTrash(_:to:at:)``'s.
extension Journal {
    /// Begins importing the song `found` at `date`: its record, importing,
    /// so a song whose folder moves into the library is known before it
    /// is listed. A song the journal has a record of is refused
    /// (``Failure/songKnown``): a song imported again is updated
    /// (``updateFound(_:)``).
    public func begin(_ found: FoundSong, at date: Date = .now) throws {
        try write {
            guard try existingRecord(of: found.id) == nil else { throw Failure.songKnown }
            context.insert(SongRecord(found, at: date))
        }
    }

    /// Ends the import of `song` at `date`, its folder in the library: it
    /// is ready, and listed. One ready already, as a scan found its folder
    /// first, stays so. Throws ``Failure/songUnknown`` for a song never
    /// begun.
    public func finish(_ song: SongID, at date: Date = .now) throws {
        try write {
            guard let record = try existingRecord(of: song) else { throw Failure.songUnknown }
            record.change(to: record.state.finished(), at: date)
        }
    }

    /// Forgets `song` if its import never finished: one ended before its
    /// folder moved into the library, which no scan will ever find. A
    /// song ready, or one the journal has no record of, is left as it
    /// is, whatever asks, so there is no time to guard.
    public func abandon(_ song: SongID) throws {
        guard let record = try existingRecord(of: song), record.state == .importing else { return }
        try write { context.delete(record) }
    }

    /// Keeps what an import of a song the library has found: its new
    /// tracks, which play from now on, and the recording's
    /// length, tuning and tempo found. Its title, and a tempo a person
    /// confirmed, stay the person's; a tag the file lacked keeps the one
    /// the song has. Throws ``Failure/songUnknown``
    /// for a song the journal has no record of.
    public func updateFound(_ found: FoundSong) throws {
        try write {
            guard let record = try existingRecord(of: found.id) else { throw Failure.songUnknown }
            record.stemsID = found.stemsID
            record.recordingSeconds = found.recordingSeconds
            record.recordingTuningSemitones = found.recordingTuningSemitones
            record.foundTempoBPM = found.foundTempoBPM
            record.artist = found.artist ?? record.artist
            record.album = found.album ?? record.album
        }
    }

    /// Brings the songs' records in line with `folders`, the songs a scan
    /// begun at `scanStartedAt` found in the library: a song still
    /// importing whose folder is there is ready, as an import cut short
    /// after its folder moved in leaves it. A record whose state changed
    /// since the scan began is left as it is: the scan may have missed
    /// what changed it. Writes nothing when nothing changes. Returns the
    /// library's songs as they then are, read with the same fetch, so a
    /// reload reads the records once: each fetch of them loads their
    /// sections', chords' and lyrics' keys too.
    @discardableResult
    public func syncSongs(_ folders: Set<SongID>, scanStartedAt: Date) throws -> LibrarySongs {
        let records = try context.fetch(FetchDescriptor<SongRecord>())
        let found = records.filter {
            folders.contains($0.songID) && $0.state.found() != $0.state
                && $0.stateChangedAt < scanStartedAt
        }
        if !found.isEmpty {
            try write {
                for record in found { record.change(to: record.state.found(), at: .now) }
                songsBack = Set(found.map(\.songID))
            }
        }
        return LibrarySongs(records, folders: folders, foundInTrash: songsFoundInTrash)
    }

    /// The library's songs as a read of it lists them, after a scan begun
    /// at `scanStartedAt` found `folders` (``syncSongs(_:scanStartedAt:)``),
    /// with those in the Trash whose folders it still holds, which
    /// `stillHeld` looks for away from the journal's actor. A song ready
    /// whose folder the scan didn't find is looked for in the Trash too,
    /// by `foldersInTrash`, which says where the Trash holds the folder
    /// of each song it is asked about that it holds: one there is noted
    /// in the Trash (``noteFoundInTrash(_:scanStartedAt:)``), as a crash
    /// between a move to the Trash and its note, or Finder's Move to
    /// Trash, leaves it; the read says which it noted, for the other
    /// windows to read again. Throws `CancellationError` once its task is given
    /// up, at any point, the looks in the Trash included: a window's list
    /// read again gives up the read before it, and the read given up must
    /// show nothing it found, nor note it.
    public func songsListed(
        among folders: Set<SongID>, scanStartedAt: Date,
        findingInTheTrashBy foldersInTrash:
            @Sendable (Set<SongID>) async throws -> [SongID: SongFolderInTrash],
        lookingInTheTrashBy stillHeld: @Sendable ([TrashedSong]) async throws -> [TrashedSong] =
            TrashedSong.stillHeld
    ) async throws -> LibraryRead {
        try Task.checkCancellation()
        var songs = try syncSongs(folders, scanStartedAt: scanStartedAt)
        var noted: Set<SongID> = []
        if !songs.notFound.isEmpty {
            let inTrash = try await foldersInTrash(songs.notFound)
            try Task.checkCancellation()
            noted = try noteFoundInTrash(inTrash, scanStartedAt: scanStartedAt)
            // Read again whenever the Trash held one, noted here or not:
            // another window's read may have noted it as this one looked.
            if !inTrash.isEmpty {
                songs = try syncSongs(folders, scanStartedAt: scanStartedAt)
            }
        }
        let trashed = try await stillHeld(songs.inTrash)
        // Back on the journal's actor, the caller's: given up after the
        // look's last check, the read stops here.
        try Task.checkCancellation()
        return LibraryRead(songs: songs, trashed: trashed, notedInTrash: noted)
    }

    /// Adds the song `found` again: a folder in the library the journal
    /// has no record of, as after a fresh start, listed at once with what
    /// it still holds, and `tab`, the tab file found beside it, if one
    /// was. A song the journal has a record of is left as it is, as
    /// another window may have added it again first.
    public func addAgain(_ found: FoundSong, tab: AdoptedTab?, at date: Date = .now) throws {
        try write {
            guard try existingRecord(of: found.id) == nil else { return }
            let record = SongRecord(found, at: date)
            record.state = .ready
            record.tab = tab
            context.insert(record)
        }
    }
}
