import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// The songs' facts, the same for everyone, kept as their records'
/// columns and read as ``SongFacts``: what import found, joined by the
/// library to the folders it finds, and what a person said of each song.
/// A fact with rows of its own (sections, chords, lyrics) has its own
/// model and file beside this one.
extension Journal {
    /// The facts of the songs among `ids` the journal holds ready, by ID:
    /// the library's songs, as a scan of its folders lists them. A song
    /// still importing, or one the journal has no record of, isn't there.
    public func songs(withIDs ids: Set<SongID>) throws -> [SongID: SongFacts] {
        let uuids = ids.map(\.uuid)
        let ready = SongRecord.State.Kind.ready.rawValue
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(
                predicate: #Predicate { uuids.contains($0.id) && $0.stateValue == ready }))
        // The store keeps no unique key: a second record of one ID, which
        // only a bug makes and the Debug check names, is read past, not
        // trapped on as each window reads the library.
        return Dictionary(
            records.map { ($0.songID, $0.facts) }, uniquingKeysWith: { first, _ in first })
    }

    /// Confirms `song`'s tempo as `bpm`, its full speed from now on, or
    /// takes a confirmation back (nil), as Undo does: one column of the
    /// song, and no run changes, as each keeps its speed and reads its BPM
    /// anew. Throws ``Failure/songUnknown`` for a song not ready.
    public func confirmTempo(_ bpm: Double?, ofSong song: SongID) throws {
        try write { try record(of: song).confirmedTempoBPM = bpm }
    }

    /// Keeps `bpm`, the tempo of the beats found in `song`'s drums as it
    /// opens, as the tempo found in it, where it has no tempo at all, so
    /// the song has one tempo everywhere: an estimate until a person
    /// confirms one. A tempo import found stays, and so does one a person
    /// gave a song with none found, which Song Tempo's choices are worked
    /// out from. Returns whether it kept it. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    @discardableResult
    public func keepFoundTempo(_ bpm: Double, ofSong song: SongID) throws -> Bool {
        try write {
            let record = try record(of: song)
            guard record.foundTempoBPM == nil, record.confirmedTempoBPM == nil else { return false }
            record.foundTempoBPM = bpm
            return true
        }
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

    /// Keeps `bar` as `song`'s, for everyone: the beats its click counts
    /// in a bar, and where the accent falls. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    public func setBar(_ bar: SongBar, ofSong song: SongID) throws {
        try write { try record(of: song).bar = bar }
    }

    /// When a lookup last found no cover art for each of `songs`, by song;
    /// a song never looked up, or whose lookups found some, isn't there.
    public func coverArtNotFoundAt(of songs: Set<SongID>) throws -> [SongID: Date] {
        let uuids = songs.map(\.uuid)
        let records = try context.fetch(
            FetchDescriptor<SongRecord>(
                predicate: #Predicate { uuids.contains($0.id) && $0.coverArtNotFoundAt != nil }))
        return Dictionary(
            records.compactMap { record in record.coverArtNotFoundAt.map { (record.songID, $0) } },
            uniquingKeysWith: { first, _ in first })
    }

    /// Notes that a lookup at `date` found no cover art for `song`, so it
    /// isn't asked again for a while. Throws ``Failure/songUnknown`` for a
    /// song not ready.
    public func noteCoverArtNotFound(of song: SongID, at date: Date) throws {
        try write { try record(of: song).coverArtNotFoundAt = date }
    }
}
