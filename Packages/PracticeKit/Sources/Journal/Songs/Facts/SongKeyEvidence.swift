import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// What a song's likely key is worked out from, as the journal keeps it:
/// its key heard or chosen, and the chords that weigh in, those typed for
/// the drill, or else those found in it. Read as values
/// (``Journal/keyEvidence(of:)``), so the guess, which takes a while over
/// many chords found, runs away from the journal's actor.
public struct SongKeyEvidence: Hashable, Sendable {
    /// The song's key heard, and the one a person chose.
    public let key: SongKey
    /// The chords typed for the drill, in order; none read while a key is
    /// chosen.
    public let typed: [Chord]
    /// The chords found in the song, in time; none read while a key is
    /// chosen or chords are typed.
    public let found: [Chord]

    /// Evidence of `key`, and the chords `typed` and `found`.
    public init(key: SongKey, typed: [Chord] = [], found: [Chord] = []) {
        self.key = key
        self.typed = typed
        self.found = found
    }

    /// The key chosen, or else the likeliest from the chords and the key
    /// heard; nil with nothing to go on.
    public var likelyKey: ModalScale? { key.likely(typed: typed, found: found) }

    /// Each song's likely key from `evidence`, worked out away from the
    /// caller's actor, a song with nothing to go on left out. Once its task
    /// is cancelled it stops, with those worked out so far: a caller whose
    /// read a newer one took over checks `Task.isCancelled`.
    @concurrent
    public static func likelyKeys(
        of evidence: [SongID: SongKeyEvidence]
    ) async -> [SongID: ModalScale] {
        var keys: [SongID: ModalScale] = [:]
        for (song, evidence) in evidence {
            guard !Task.isCancelled else { break }
            keys[song] = evidence.likelyKey
        }
        return keys
    }
}

extension Journal {
    /// What each of `songs`' likely key is worked out from, read as values
    /// in a context that never saves, and only what weighs in: a song's
    /// key alone while one is chosen; else its chords typed; else its
    /// chords found, every such song's in one fetch, as they may be many
    /// rows. A song the journal has no record of has none.
    /// ``SongKeyEvidence/likelyKeys(of:)`` works the keys out, away from
    /// the main actor.
    public func keyEvidence(of songs: Set<SongID>) throws -> [SongID: SongKeyEvidence] {
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        let uuids = songs.map(\.uuid)
        let records = try reading.fetch(
            FetchDescriptor<SongRecord>(predicate: #Predicate { uuids.contains($0.id) }))
        let unchosen = records.filter { $0.key.chosen == nil }.map(\.id)
        let typed = Dictionary(
            grouping: try reading.fetch(
                FetchDescriptor<SongChord>(
                    predicate: #Predicate { unchosen.contains($0.song.id) },
                    sortBy: [SortDescriptor(\.position)])),
            by: \.song.id
        ).mapValues { $0.compactMap(\.chord) }
        let untyped = unchosen.filter { typed[$0, default: []].isEmpty }
        let found = Dictionary(
            grouping: try reading.fetch(
                FetchDescriptor<TimelineChord>(
                    predicate: #Predicate { untyped.contains($0.song.id) })),
            by: \.song.id
        ).mapValues { ChordTimeline(changes: $0.compactMap(\.change)).changes.map(\.chord) }
        return Dictionary(
            records.map { record in
                let evidence = SongKeyEvidence(
                    key: record.key, typed: typed[record.id] ?? [], found: found[record.id] ?? [])
                return (record.songID, evidence)
            },
            uniquingKeysWith: { first, _ in first })
    }
}
