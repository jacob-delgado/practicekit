import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// The songs' facts: what import found, joined by the library to the
/// folders it finds, and the one write of each import's steps.
extension Journal {
    /// The facts of the songs among `ids` the journal holds ready, by ID:
    /// the library's songs, as a scan of its folders lists them. A song
    /// still importing, or one the journal has no record of, isn't there.
    public func songs(withIDs ids: Set<SongID>) throws -> [SongID: SongFacts] {
        let uuids = ids.map(\.uuid)
        let ready = SongRecord.State.ready.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(
                predicate: #Predicate { uuids.contains($0.id) && $0.stateValue == ready }))
        return Dictionary(uniqueKeysWithValues: records.map { ($0.songID, $0.facts) })
    }

    /// The titles of the songs the journal holds ready or in the Trash, by
    /// ID: how a song is named where only its folder is at hand, and how
    /// history names a song gone from the library.
    public func songTitles() throws -> [SongID: String] {
        let importing = SongRecord.State.importing.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(predicate: #Predicate { $0.stateValue != importing }))
        return Dictionary(uniqueKeysWithValues: records.map { ($0.songID, $0.title) })
    }

    /// Begins importing the song `found` at `date`: its record, importing,
    /// so a song whose folder moves into the library is known before it
    /// is listed. A song the journal has a record of is refused
    /// (``Failure/songKnown``): a song imported again is updated
    /// (``updateFound(_:at:)``).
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

    /// Confirms `song`'s tempo as `bpm`, its full speed from now on, or
    /// takes a confirmation back (nil), as Undo does: one column of the
    /// song, and no run changes, as each keeps its speed and reads its BPM
    /// anew. Throws ``Failure/songUnknown`` for a song not ready.
    public func confirmTempo(_ bpm: Double?, ofSong song: SongID) throws {
        try write { try record(of: song).confirmedTempoBPM = bpm }
    }

    /// Keeps `heard` as the key heard in `song`'s sound, found as it
    /// opens; a key a person chose stays. Throws ``Failure/songUnknown``
    /// for a song not ready.
    public func keepHeardKey(_ heard: ModalScale, ofSong song: SongID) throws {
        try write { try record(of: song).key.heard = heard }
    }

    /// Keeps `chosen` as `song`'s key, as a person chose it, for everyone.
    /// Throws ``Failure/songUnknown`` for a song not ready.
    public func chooseKey(_ chosen: ModalScale, ofSong song: SongID) throws {
        try write { try record(of: song).key.chosen = chosen }
    }

    /// Keeps `tuning` as how `song` was recorded, as a person said, for
    /// everyone. Throws ``Failure/songUnknown`` for a song not ready.
    public func setTuning(_ tuning: SongTuning, ofSong song: SongID) throws {
        try write { try record(of: song).tuning = tuning }
    }

    /// Keeps `tab` as `song`'s tab, for everyone: adopted, placed again,
    /// or none, removed. Its file, named for its identity, is written
    /// before and deleted after (`SongTab` in Tabs). Throws
    /// ``Failure/songUnknown`` for a song not ready.
    public func setTab(_ tab: AdoptedTab?, ofSong song: SongID) throws {
        try write { try record(of: song).tab = tab }
    }

    /// When a lookup last found no cover art for each of `songs`, by song;
    /// a song never looked up, or whose lookups found some, isn't there.
    public func coverArtNotFoundAt(of songs: Set<SongID>) throws -> [SongID: Date] {
        let uuids = songs.map(\.uuid)
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(
                predicate: #Predicate { uuids.contains($0.id) && $0.coverArtNotFoundAt != nil }))
        return Dictionary(
            uniqueKeysWithValues: records.compactMap { record in
                record.coverArtNotFoundAt.map { (record.songID, $0) }
            })
    }

    /// Notes that a lookup at `date` found no cover art for `song`, so it
    /// isn't asked again for a while. Throws ``Failure/songUnknown`` for a
    /// song not ready.
    public func noteCoverArtNotFound(of song: SongID, at date: Date) throws {
        try write { try record(of: song).coverArtNotFoundAt = date }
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
    /// tracks, at their gain, which play from now on, and the recording's
    /// length, tuning and tempo found. Its title, and a tempo a person
    /// confirmed, stay the person's; a tag the file lacked keeps the one
    /// the song has. Throws ``Failure/songUnknown``
    /// for a song the journal has no record of.
    public func updateFound(_ found: FoundSong) throws {
        try write {
            guard let record = try existingRecord(of: found.id) else { throw Failure.songUnknown }
            record.stemsID = found.stemsID
            record.stemsGainDB = found.stemsGainDB
            record.recordingSeconds = found.recordingSeconds
            record.recordingTuningSemitones = found.recordingTuningSemitones
            record.foundTempoBPM = found.foundTempoBPM
            record.artist = found.artist ?? record.artist
            record.album = found.album ?? record.album
        }
    }

    /// Gives `song` the title `title`: a rename, which leaves its folder,
    /// named for its ID, and everything named by it as they are.
    public func setTitle(_ title: String, ofSong song: SongID) throws {
        try write {
            guard let record = try existingRecord(of: song) else { throw Failure.songUnknown }
            record.title = title
        }
    }

    /// Brings the songs' records in line with `folders`, the songs a scan
    /// begun at `scanStartedAt` found in the library: a song still
    /// importing whose folder is there is ready, as an import cut short
    /// after its folder moved in leaves it. A record whose state changed
    /// since the scan began is left as it is: the scan may have missed
    /// what changed it. Writes nothing when nothing changes. Returns the
    /// folders it has no record of: songs PracticeKit has no details
    /// for, which Add Again lists (``addAgain(_:tab:at:)``).
    @discardableResult
    public func syncSongs(_ folders: Set<SongID>, scanStartedAt: Date) throws -> Set<SongID> {
        let uuids = folders.map(\.uuid)
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(predicate: #Predicate { uuids.contains($0.id) }))
        let found = records.filter {
            $0.state.found() != $0.state && $0.stateChangedAt < scanStartedAt
        }
        if !found.isEmpty {
            try write {
                for record in found { record.change(to: record.state.found(), at: .now) }
            }
        }
        return folders.subtracting(records.map(\.songID))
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
}

extension Journal {
    /// Notes that `song`'s folder went to the Trash, to `folder`, at
    /// `date`: the song leaves the library's list, its history stays.
    /// Throws ``Failure/songUnknown`` for a song not listed.
    public func moveToTrash(_ song: SongID, to folder: URL, at date: Date = .now) throws {
        try write {
            guard let record = try existingRecord(of: song) else { throw Failure.songUnknown }
            record.change(to: try record.state.trashed(), at: date)
            record.trashedPath = folder.path(percentEncoded: false)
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

    /// The songs in the Trash whose folders it still holds, the newest
    /// first: those Put Back can bring back. One whose folder the Trash
    /// no longer holds is history only, listed nowhere.
    public func songsInTrash() throws -> [TrashedSong] {
        let inTrash = SongRecord.State.inTrash.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(
                predicate: #Predicate { $0.stateValue == inTrash },
                sortBy: [SortDescriptor(\.stateChangedAt, order: .reverse)]))
        return records.compactMap { record in
            guard let path = record.trashedPath, FileManager.default.fileExists(atPath: path)
            else { return nil }
            return TrashedSong(
                id: record.songID, title: record.title, since: record.stateChangedAt,
                folder: URL(filePath: path, directoryHint: .isDirectory))
        }
    }
}
