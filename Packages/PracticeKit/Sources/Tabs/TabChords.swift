import Library
import PracticeVocabulary
import Theory

/// A chord written over a tab's bar: the song's chord there, and whether
/// the bar plays it by holding it down.
public struct BarChord: Equatable, Sendable {
    /// The chord, as the recording has it.
    public let chord: Chord
    /// Where it's written, in seconds: the bar's start, or the change
    /// within it.
    public let start: Double
    /// Whether the notes under it pick out the chord: all of them its
    /// notes, on three strings or more, each string keeping one fret. An
    /// arpeggio, played by holding the chord down and letting it ring.
    public let isHeld: Bool
}

extension TabSync {
    /// The chords over the bar at `index` (a played bar's), from
    /// `timeline`: the one sounding as it starts, then each change in it.
    /// A change within a sixteenth of the bar's length of its line is
    /// written at the line, as one added by hand lands a moment off.
    public func chords(
        overBar index: Int, from timeline: ChordTimeline, tuning: [Int]
    )
        -> [BarChord]
    {
        guard bars.indices.contains(index) else { return [] }
        let bar = bars[index]
        let slack = (bar.end - bar.start) / 16
        let opening = timeline.index(at: bar.start + slack).map { [(chord: $0, start: bar.start)] }
        let inside = timeline.changes.indices
            .filter { bar.start + slack < timeline.changes[$0].time }
            .filter { timeline.changes[$0].time < bar.end - slack }
            .map { (chord: $0, start: timeline.changes[$0].time) }
        let spans = (opening ?? []) + inside
        return spans.enumerated().map { offset, span in
            // A note a moment before a change is the change's.
            let notes = bar.notes.filter { note in
                let owner = spans.lastIndex { $0.start - slack <= note.start } ?? 0
                return owner == offset
            }
            let chord = timeline.changes[span.chord].chord
            return BarChord(
                chord: chord, start: span.start,
                isHeld: Self.picksOut(chord, with: notes, tuning: tuning))
        }
    }

    /// Whether `notes` are all `chord`'s, on three strings or more, each
    /// string keeping one fret: a shape held down.
    private static func picksOut(_ chord: Chord, with notes: [PlacedNote], tuning: [Int]) -> Bool {
        let frets = Dictionary(grouping: notes, by: \.string).mapValues { Set($0.map(\.fret)) }
        return frets.count >= 3 && frets.values.allSatisfy { $0.count == 1 }
            && notes.allSatisfy { note in
                tuning.indices.contains(note.string)
                    && chord.contains(PitchClass(tuning[note.string] + note.fret))
            }
    }
}
