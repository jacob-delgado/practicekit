import Foundation
import PracticeVocabulary
import SwiftData

/// A line of a song's lyrics, the same for everyone: its words, empty for
/// a gap between verses, and when it is sung, if that is known, at its
/// position from the first, 0, in the order sung.
@Model
final class LyricLine {
    var id = UUID()
    /// The song it is a line of.
    var song: SongRecord
    /// Where it comes in the lyrics, from 0.
    var position = 0
    /// Seconds into the song when it is sung; nil when not known.
    var timeSeconds: Double?
    /// The words.
    var text = ""

    /// `line`, at `position` of `song`'s lyrics.
    init(_ line: SongLyrics.Line, at position: Int, of song: SongRecord) {
        self.song = song
        self.position = position
        timeSeconds = line.time
        text = line.text
    }

    /// The line, as the lyrics read it.
    var line: SongLyrics.Line { SongLyrics.Line(time: timeSeconds, text: text) }
}
