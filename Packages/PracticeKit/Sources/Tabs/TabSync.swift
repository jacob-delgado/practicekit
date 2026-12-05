import Foundation

/// A tab laid over a recording: its bars, in the order they're played,
/// each at its time in the song. Quarter notes follow the song's beats from
/// the moment bar 1 starts, so the tab keeps time with the band as they
/// speed up or slow down; without beats it follows the tab's own tempo.
public struct TabSync: Equatable, Sendable {
    /// A bar as played, placed in the song.
    public struct PlacedBar: Equatable, Sendable {
        /// Its number as written, from 1: a repeated bar keeps its number.
        public let number: Int
        /// When it starts and ends in the song, in seconds.
        public let start: Double
        /// When it ends.
        public let end: Double
        /// Its notes, each at its time in the song.
        public let notes: [PlacedNote]
    }

    /// A note placed in the song.
    public struct PlacedNote: Equatable, Sendable {
        /// The string, 0 the lowest.
        public let string: Int
        /// The fret.
        public let fret: Int
        /// When it's played, in seconds.
        public let start: Double
        /// When it ends.
        public let end: Double
        /// Whether it continues a tied note.
        public let isTied: Bool
    }

    /// The bars in the order they're played.
    public let bars: [PlacedBar]

    /// `tab` with bar 1 at `start` seconds, its quarter notes on `beats`
    /// (the song's beats in seconds), `beatsPerQuarter` song beats to each
    /// (2 when the song's beats come twice as fast as the tab's quarters).
    public init(tab: Tab, start: Double, beats: [Double], beatsPerQuarter: Double = 1) {
        let clock = Clock(
            start: start, beats: beats, beatsPerQuarter: beatsPerQuarter, tempo: tab.tempo)
        var quarter = 0.0
        bars = tab.playedBars.map { index in
            let bar = tab.bars[index]
            let notes = bar.notes.map { note in
                PlacedNote(
                    string: note.string, fret: note.fret,
                    start: clock.time(quarter + note.start),
                    end: clock.time(quarter + note.start + note.length), isTied: note.isTied)
            }
            let placed = PlacedBar(
                number: index + 1, start: clock.time(quarter),
                end: clock.time(quarter + bar.length), notes: notes)
            quarter += bar.length
            return placed
        }
    }

    /// The played bar sounding at `time`, if any.
    public func bar(at time: Double) -> Int? {
        bars.lastIndex { $0.start <= time && time < $0.end }
    }

    /// The span from the first time bar `first` is played to the end of the
    /// first bar `last` played after it: for looping bars by number.
    public func span(fromBar first: Int, toBar last: Int) -> ClosedRange<Double>? {
        guard let from = bars.firstIndex(where: { $0.number == first }),
            let to = bars[from...].firstIndex(where: { $0.number == last })
        else { return nil }
        return bars[from].start...bars[to].end
    }

    /// Turns quarter notes from bar 1 into seconds in the song.
    private struct Clock {
        let start: Double
        let beats: [Double]
        let first: Int
        let beatsPerQuarter: Double
        let secondsPerQuarter: Double

        init(start: Double, beats: [Double], beatsPerQuarter: Double, tempo: Double) {
            self.start = start
            self.beats = beats.count > 1 ? beats : []
            // The beat bar 1 starts on: the first at or after `start`, give
            // or take a twentieth of a second.
            first = beats.firstIndex { $0 >= start - 0.05 } ?? beats.count
            self.beatsPerQuarter = beatsPerQuarter > 0 ? beatsPerQuarter : 1
            secondsPerQuarter = 60 / (tempo > 0 ? tempo : 120)
        }

        func time(_ quarter: Double) -> Double {
            guard beats.count > 1, first < beats.count else {
                return start + quarter * secondsPerQuarter
            }
            let position = Double(first) + quarter * beatsPerQuarter
            guard position.isFinite, abs(position) < 1e12 else {
                return start + quarter * secondsPerQuarter
            }
            let below = Int(position.rounded(.down))
            if below + 1 < beats.count, below >= 0 {
                let fraction = position - Double(below)
                return beats[below] + (beats[below + 1] - beats[below]) * fraction
            }
            // Past the last beat: on at the pace of the last few.
            let recent = beats.suffix(9)
            guard let earliest = recent.first, let latest = recent.last, recent.count > 1 else {
                return start + quarter * secondsPerQuarter
            }
            let pace = (latest - earliest) / Double(recent.count - 1)
            return latest + (position - Double(beats.count - 1)) * pace
        }
    }
}
