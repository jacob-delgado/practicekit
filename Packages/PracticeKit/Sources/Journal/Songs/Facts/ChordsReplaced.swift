import Foundation
import PracticeVocabulary

/// A song's chords in time replaced, by Find Chords or its Undo or Redo:
/// those kept before and those kept after, each with when they were found
/// and last corrected. ``Journal/restoreChords(before:of:)`` puts the
/// ones before back, while the song still has the ones after.
public struct ChordsReplaced: Sendable {
    /// A song's chords in time as kept, with when they were found and last
    /// corrected, which say where they came from.
    struct Kept: Equatable, Sendable {
        let changes: [ChordTimeline.Change]
        let foundAt: Date?
        let correctedAt: Date?

        /// The chords `record` keeps.
        init(_ record: SongRecord) {
            changes = ChordTimeline(changes: (record.timeline ?? []).compactMap(\.change)).changes
            foundAt = record.chordsFoundAt
            correctedAt = record.chordsCorrectedAt
        }
    }

    let before: Kept
    let after: Kept
}
