import Foundation
import PracticeVocabulary
import SwiftData

/// A take a person recorded of a song: where it starts in the song's
/// separated tracks, the speed it was recorded at, when, and whether it
/// plays along. Its sound is a file beside the song, named for `id`, in
/// its person's takes folder; the row is what says the take is kept,
/// and whose.
@Model
final class TakeRecord {
    /// The take's identity, which names its sound.
    var id = UUID()
    /// Who recorded it, one way.
    var person: Person
    /// The song it was recorded over, one way.
    var song: SongRecord
    /// Where it starts in the song, as a frame of its separated tracks.
    var sourceStartStemFrame = 0
    /// The speed the song played at as it was recorded.
    var speed = 1.0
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
            recordedAt: recordedAt, isHeard: isHeard)
    }

    /// Keeps `take`'s columns but its identity, which names the row.
    func keep(_ take: TakeFacts) {
        sourceStartStemFrame = take.sourceStartStemFrame
        speed = take.speed
        recordedAt = take.recordedAt
        isHeard = take.isHeard
    }
}
