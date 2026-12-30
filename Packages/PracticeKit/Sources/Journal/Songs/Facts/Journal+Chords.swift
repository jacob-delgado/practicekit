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
        return Self.chordTimeline(of: record)
    }

    /// `record`'s chords in time, as ``chordTimeline(of:)`` reads them.
    private static func chordTimeline(of record: SongRecord) -> ChordTimeline? {
        let rows = record.timeline ?? []
        guard let source = record.chordsSource ?? (rows.isEmpty ? nil : .found) else { return nil }
        return ChordTimeline(changes: rows.compactMap(\.change), source: source)
    }

    /// Keeps `found`, the chords Find Chords found in `song`'s sound at
    /// `date`, none included, in place of the chords found before,
    /// returning what it replaced, for Edit › Undo
    /// (``restoreChords(before:of:)``). Throws ``Failure/chordsChanged``
    /// while it has chords a person changed, found or added, and any are
    /// left (``ChordTimeline/isChangedByAPerson``), which only
    /// ``replaceChords(withFound:of:at:)`` replaces, and
    /// ``Failure/songUnknown`` for a song not ready.
    @discardableResult
    public func keepFoundChords(
        _ found: [ChordTimeline.Change], of song: SongID, at date: Date = .now
    ) throws -> ChordsReplaced {
        try replacing(song) { record in
            guard Self.chordTimeline(of: record)?.isChangedByAPerson != true else {
                throw Failure.chordsChanged
            }
            keepFound(found, in: record, at: date)
        }
    }

    /// Keeps `found`, the chords Find Chords found in `song`'s sound at
    /// `date`, none included, in place of the chords it has, a person's
    /// changes too, as they said the draft may replace them: found, and no
    /// one's corrections. Returns what it replaced, for Edit › Undo
    /// (``restoreChords(before:of:)``). Throws ``Failure/songUnknown`` for
    /// a song not ready.
    @discardableResult
    public func replaceChords(
        withFound found: [ChordTimeline.Change], of song: SongID, at date: Date = .now
    ) throws -> ChordsReplaced {
        try replacing(song) { keepFound(found, in: $0, at: date) }
    }

    /// Puts back the chords `replaced` replaced in `song`, with when they
    /// were found and last corrected, as Edit › Undo of Find Chords does,
    /// returning what it replaced in turn, which Redo puts back. Throws
    /// ``Failure/chordsChanged`` unless the song still has the chords
    /// that replaced them, whenever they were last corrected: a change
    /// made since, in another window, stays. Throws
    /// ``Failure/songUnknown`` for a song not ready.
    @discardableResult
    public func restoreChords(
        before replaced: ChordsReplaced, of song: SongID
    ) throws -> ChordsReplaced {
        try replacing(song) { record in
            // The chords Undo would overwrite, not their dates: a change
            // stepped back by its own Undo leaves the same chords,
            // corrected since.
            guard ChordsReplaced.Kept(record).changes == replaced.after.changes else {
                throw Failure.chordsChanged
            }
            keep(ChordTimeline(changes: replaced.before.changes), in: record)
            record.chordsFoundAt = replaced.before.foundAt
            record.chordsCorrectedAt = replaced.before.correctedAt
        }
    }

    /// Replaces `song`'s chords in time by `replacing` its record, saved,
    /// returning those it kept before and after, as read from the record.
    private func replacing(
        _ song: SongID, by replacing: (SongRecord) throws -> Void
    ) throws -> ChordsReplaced {
        let (record, before) = try write {
            let record = try record(of: song)
            let before = ChordsReplaced.Kept(record)
            try replacing(record)
            return (record, before)
        }
        // Read once saved, as the chords it removed leave the record's
        // timeline only then.
        return ChordsReplaced(before: before, after: ChordsReplaced.Kept(record))
    }

    /// Keeps `timeline` as `song`'s chords in time, as a person changed
    /// them at `date`: corrected, so finding them again asks first.
    /// Returns what it replaced, for Edit › Undo
    /// (``undoCorrection(_:keeping:of:at:)``). Throws
    /// ``Failure/songUnknown`` for a song not ready.
    @discardableResult
    public func correctChords(
        _ timeline: ChordTimeline, of song: SongID, at date: Date = .now
    ) throws -> ChordsReplaced {
        try replacing(song) { record in
            keep(timeline, in: record)
            record.chordsCorrectedAt = date
        }
    }

    /// Keeps `timeline`, the chords with the change that replaced
    /// `corrected`'s undone, as Edit › Undo of a person's change does,
    /// keeping any change made since. Chords back as they were before it
    /// are dated as they were, so a draft found reads as found again;
    /// others are corrected at `date`. Returns what it replaced, which
    /// Redo undoes in turn. Throws ``Failure/songUnknown`` for a song not
    /// ready.
    @discardableResult
    public func undoCorrection(
        _ corrected: ChordsReplaced, keeping timeline: ChordTimeline, of song: SongID,
        at date: Date = .now
    ) throws -> ChordsReplaced {
        try replacing(song) { record in
            keep(timeline, in: record)
            guard timeline.changes == corrected.before.changes else {
                record.chordsCorrectedAt = date
                return
            }
            record.chordsFoundAt = corrected.before.foundAt
            record.chordsCorrectedAt = corrected.before.correctedAt
        }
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
