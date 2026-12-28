import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// A take a person recorded of a song: where it starts in the song's
/// separated tracks, the speed and pitch it was recorded at, when, and
/// whether it plays along. Its sound is a file beside the song, named
/// for `id`, in its person's takes folder; the row is what says the take
/// is kept, and whose. Read by its identity, by person and song for the
/// player's list, and by person and date for a report.
@Model
final class TakeRecord {
    #Index<TakeRecord>([\.id], [\.person, \.song], [\.person, \.recordedAt])

    /// The take's identity, which names its sound.
    var id = UUID()
    /// Who recorded it, one way.
    var person: Person
    /// The song it was recorded over, one way.
    var song: SongRecord
    /// Where it starts in the song, as a frame of its separated tracks,
    /// which are at 44.1 kHz.
    var sourceStartStemFrame = 0
    /// The speed the song played at as it was recorded.
    var speed = 1.0
    /// The Key the song played in as it was recorded.
    var keyShiftSemitones = 0
    /// The semitones Match Your Tuner moved the recording as it was
    /// recorded, on top of Key: 0 with it off.
    var tuningCorrectionSemitones = 0.0
    /// When it was recorded.
    var recordedAt = Date.now
    /// Whether it plays along with the song.
    var isHeard = true

    /// `take`, recorded by `person` over `song`.
    init(_ take: TakeFacts, of song: SongRecord, recordedBy person: Person) {
        id = take.id
        self.person = person
        self.song = song
        keep(take)
    }

    /// The take as kept.
    var facts: TakeFacts {
        TakeFacts(
            id: id, sourceStartStemFrame: sourceStartStemFrame, speed: speed,
            pitch: PlayedPitch(
                keyShift: KeyShift(semitones: keyShiftSemitones),
                tuningCorrectionSemitones: tuningCorrectionSemitones),
            recordedAt: recordedAt, isHeard: isHeard)
    }

    /// Keeps `take`'s columns but its identity, which names the row.
    func keep(_ take: TakeFacts) {
        sourceStartStemFrame = take.sourceStartStemFrame
        speed = take.speed
        keyShiftSemitones = take.pitch.keyShift.semitones
        tuningCorrectionSemitones = take.pitch.tuningCorrectionSemitones
        recordedAt = take.recordedAt
        isHeard = take.isHeard
    }
}
