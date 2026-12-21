import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// A song's chords, the same for everyone: the progression a person typed
/// for the chord changes step, and its chords in time, found in its sound
/// and corrected by a person. Each is kept in place, a chord by its
/// position, a change by its time.
extension Journal {
    /// `song`'s progression, in order, repeats included; none for a song
    /// the journal has no record of.
    public func progression(of song: SongID) throws -> [Chord] {
        guard let record = try existingRecord(of: song) else { return [] }
        return Self.progression(of: record)
    }

    /// Keeps `chords` as `song`'s progression, for everyone. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    public func setProgression(_ chords: [Chord], of song: SongID) throws {
        try write {
            let record = try record(of: song)
            let rows = Dictionary(
                (record.chords ?? []).map { ($0.position, $0) },
                uniquingKeysWith: { first, _ in first })
            for (position, chord) in chords.enumerated() {
                if let row = rows[position] {
                    row.symbol = chord.symbol
                } else {
                    context.insert(SongChord(chord, at: position, of: record))
                }
            }
            for row in rows.values where row.position >= chords.count { context.delete(row) }
        }
    }

    /// `song`'s chords in time, as found and corrected, and where they
    /// came from; nil while none were ever found or added, and for a song
    /// the journal has no record of.
    public func chordTimeline(of song: SongID) throws -> ChordTimeline? {
        guard let record = try existingRecord(of: song) else { return nil }
        let rows = record.timeline ?? []
        guard let source = record.chordsSource ?? (rows.isEmpty ? nil : .found) else { return nil }
        return ChordTimeline(changes: rows.compactMap(\.change), source: source)
    }

    /// Keeps `found`, the chords Find Chords found in `song`'s sound at
    /// `date`, none included, in place of the chords found before. Throws
    /// ``Failure/chordsChanged`` while it has chords a person changed,
    /// found or added, which only ``replaceChords(withFound:of:at:)``
    /// replaces, and ``Failure/songUnknown`` for a song not ready.
    public func keepFoundChords(
        _ found: [ChordTimeline.Change], of song: SongID, at date: Date = .now
    ) throws {
        try write {
            let record = try record(of: song)
            guard record.chordsCorrectedAt == nil else { throw Failure.chordsChanged }
            keepFound(found, in: record, at: date)
        }
    }

    /// Keeps `found`, the chords Find Chords found in `song`'s sound at
    /// `date`, none included, in place of the chords it has, a person's
    /// changes too, as they said the draft may replace them: found, and no
    /// one's corrections. Throws ``Failure/songUnknown`` for a song not
    /// ready.
    public func replaceChords(
        withFound found: [ChordTimeline.Change], of song: SongID, at date: Date = .now
    ) throws {
        try write {
            let record = try record(of: song)
            keepFound(found, in: record, at: date)
        }
    }

    /// Keeps `timeline` as `song`'s chords in time, as a person changed
    /// them at `date`: corrected, so finding them again asks first. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    public func correctChords(
        _ timeline: ChordTimeline, of song: SongID, at date: Date = .now
    ) throws {
        try write {
            let record = try record(of: song)
            keep(timeline, in: record)
            record.chordsCorrectedAt = date
        }
    }

    /// Each of `songs`' likely key, by song: the key a person chose, or
    /// else the likeliest from the key heard and its chords, typed or,
    /// with none typed, found. A song with nothing to go on, or one the
    /// journal has no record of, has none. Every song's chords in time
    /// may be many rows, so they are read in a context that never saves.
    public func likelyKeys(of songs: Set<SongID>) throws -> [SongID: ModalScale] {
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        let uuids = songs.map(\.uuid)
        let records = try reading.fetch(
            FetchDescriptor<SongRecord>(predicate: #Predicate { uuids.contains($0.id) }))
        var keys: [SongID: ModalScale] = [:]
        for record in records {
            let typed = Self.progression(of: record)
            let found =
                typed.isEmpty
                ? ChordTimeline(changes: (record.timeline ?? []).compactMap(\.change)).changes
                    .map(\.chord) : []
            keys[record.songID] = record.key.likely(typed: typed, found: found)
        }
        return keys
    }

    /// Keeps `found` as `record`'s chords in time, found at `date`, with
    /// no one's corrections.
    private func keepFound(_ found: [ChordTimeline.Change], in record: SongRecord, at date: Date) {
        keep(ChordTimeline(changes: found), in: record)
        record.chordsFoundAt = date
        record.chordsCorrectedAt = nil
    }

    /// `record`'s progression, in order.
    private static func progression(of record: SongRecord) -> [Chord] {
        (record.chords ?? []).sorted { $0.position < $1.position }.compactMap(\.chord)
    }

    /// Keeps `timeline`'s changes as `record`'s, in place by time: a
    /// change at a time it has renames its row, and a row at a time
    /// `timeline` hasn't goes.
    private func keep(_ timeline: ChordTimeline, in record: SongRecord) {
        let rows = Dictionary(
            (record.timeline ?? []).map { ($0.timeSeconds, $0) },
            uniquingKeysWith: { first, _ in first })
        for change in timeline.changes {
            if let row = rows[change.time] {
                row.symbol = change.chord.symbol
            } else {
                context.insert(TimelineChord(change, of: record))
            }
        }
        let times = Set(timeline.changes.map(\.time))
        for row in rows.values where !times.contains(row.timeSeconds) { context.delete(row) }
    }
}
