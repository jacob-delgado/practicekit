import Foundation
import PracticeVocabulary
import SwiftData
import Theory

/// A chord of a song in time, the same for everyone: found in its sound,
/// or added or corrected by a person, sounding from `timeSeconds` until
/// the next. Time orders them, one at each time.
@Model
final class TimelineChord {
    var id = UUID()
    /// The song it is a chord of.
    var song: SongRecord
    /// When it starts, in seconds of the song.
    var timeSeconds = 0.0
    /// The chord, as `Chord(symbol:)` spells it.
    var symbol = ""

    /// `change`, of `song`.
    init(_ change: ChordTimeline.Change, of song: SongRecord) {
        self.song = song
        timeSeconds = change.time
        symbol = change.chord.symbol
    }

    /// The change; nil for a symbol this build can't read, which the
    /// journal never writes.
    var change: ChordTimeline.Change? {
        Chord(symbol: symbol).map { ChordTimeline.Change(time: timeSeconds, chord: $0) }
    }
}
