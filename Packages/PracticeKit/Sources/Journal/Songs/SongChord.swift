import Foundation
import SwiftData
import Theory

/// A chord of a song's progression, the same for everyone: the chords a
/// person typed for the chord changes step, in the order they come,
/// repeats included, at its position from the first, 0.
@Model
final class SongChord {
    var id = UUID()
    /// The song it is a chord of.
    var song: SongRecord
    /// Where it comes in the progression, from 0.
    var position = 0
    /// The chord, as `Chord(symbol:)` spells it.
    var symbol = ""

    /// `chord`, at `position` of `song`'s progression.
    init(_ chord: Chord, at position: Int, of song: SongRecord) {
        self.song = song
        self.position = position
        symbol = chord.symbol
    }

    /// The chord; nil for a symbol this build can't read, which the
    /// journal never writes.
    var chord: Chord? { Chord(symbol: symbol) }
}
