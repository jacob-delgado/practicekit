import Foundation
import Library
import PracticeVocabulary
import Tabs
import Testing
import Theory

/// The song's chords written over a tab's bars.
struct TabChordsTests {
    private static func chord(_ symbol: String) -> Chord {
        Chord(symbol: symbol) ?? Chord(root: PitchClass(0), quality: .major)
    }

    private static func notes(_ frets: [(string: Int, fret: Int)]) -> [Tab.Note] {
        frets.enumerated().map { index, note in
            .init(string: note.string, fret: note.fret, start: Double(index), length: 1)
        }
    }

    /// Four bars of 4/4 at 120 from the start, two seconds each: a G
    /// arpeggio; a melody on one string; a D arpeggio; and a rest.
    private static let sync = TabSync(
        tab: Tab(
            title: "", part: "", tuning: Tab.standard, tempo: 120,
            bars: [
                .init(notes: notes([(0, 3), (1, 2), (2, 0), (3, 0)])),
                .init(notes: notes([(4, 1), (4, 3), (4, 1), (4, 0)])),
                .init(notes: notes([(2, 0), (3, 2), (4, 3), (5, 2)])),
                .init(notes: []),
            ]),
        start: 0, beats: [])

    /// G, C, D a little after bar 3's line, then G and C halfway through
    /// bar 4.
    private static let timeline = ChordTimeline(
        changes: [(0, "G"), (2, "C"), (4.1, "D"), (6, "G"), (7, "C")].map {
            .init(time: $0, chord: chord($1))
        })

    @Test func eachBarIsHeadedByItsChordAndEachChangeInIt() {
        // Act
        let chords = Self.sync.bars.indices.map {
            Self.sync.chords(overBar: $0, from: Self.timeline, tuning: Tab.standard)
        }

        // Assert: D, a moment late, is written at bar 3's line
        #expect(chords.map { $0.map(\.chord.symbol) } == [["G"], ["C"], ["D"], ["G", "C"]])
        #expect(chords.map { $0.map(\.start) } == [[0], [2], [4], [6, 7]])
    }

    @Test func aBarPickingOutItsChordIsPlayedHoldingIt() {
        // Act
        let held = Self.sync.bars.indices.map {
            Self.sync.chords(overBar: $0, from: Self.timeline, tuning: Tab.standard)
                .map(\.isHeld)
        }

        // Assert: the arpeggios, not the melody or the rest
        #expect(held == [[true], [false], [true], [false, false]])
    }

    @Test func aStringThatChangesFretIsNotAHeldChord() {
        // Arrange: G's notes, but the G string moves from G to B
        let sync = TabSync(
            tab: Tab(
                title: "", part: "", tuning: Tab.standard, tempo: 120,
                bars: [.init(notes: Self.notes([(0, 3), (2, 0), (3, 0), (3, 4)]))]),
            start: 0, beats: [])

        // Act
        let chords = sync.chords(overBar: 0, from: Self.timeline, tuning: Tab.standard)

        // Assert
        #expect(chords.map(\.isHeld) == [false])
    }

    @Test func withoutChordsNothingIsWritten() {
        // Act
        let chords = Self.sync.chords(overBar: 0, from: ChordTimeline(), tuning: Tab.standard)

        // Assert
        #expect(chords.isEmpty)
    }
}
