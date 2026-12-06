import Foundation
import Library
import Testing
import Theory

struct ChordTimelineTests {
    private static func chord(_ symbol: String) -> Chord {
        Chord(symbol: symbol) ?? Chord(root: PitchClass(0), quality: .major)
    }

    /// G at 0, C at 4, D at 8.
    private static let draft = ChordTimeline(changes: [
        .init(time: 8, chord: chord("D")), .init(time: 0, chord: chord("G")),
        .init(time: 4, chord: chord("C")),
    ])

    @Test func changesAreKeptByTimeAndRepeatsMerge() {
        // Act
        let timeline = ChordTimeline(changes: [
            .init(time: 0, chord: Self.chord("G")), .init(time: 2, chord: Self.chord("G")),
            .init(time: 4, chord: Self.chord("C")),
        ])

        // Assert: the second G was no change
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C"])
        #expect(Self.draft.changes.map(\.time) == [0, 4, 8])
        #expect(!Self.draft.isCorrected)
    }

    @Test(arguments: [(0.0, 0), (3.99, 0), (4.0, 1), (100.0, 2)])
    func theChordSoundingIsTheLastToHaveStarted(time: Double, index: Int) {
        // Act & Assert
        #expect(Self.draft.index(at: time) == index)
    }

    @Test func eachChordLastsUntilTheNextOrTheSongsEnd() {
        // Act & Assert
        #expect(Self.draft.end(of: 0, songEnd: 12) == 4)
        #expect(Self.draft.end(of: 2, songEnd: 12) == 12)
    }

    @Test func renamingCorrectsTheDraft() {
        // Arrange
        var timeline = Self.draft

        // Act
        timeline.rename(1, to: Self.chord("Cm"))

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "Cm", "D"])
        #expect(timeline.isCorrected)
    }

    @Test func removingAChangeLetsTheOneBeforeLastLonger() {
        // Arrange
        var timeline = Self.draft

        // Act
        timeline.remove(1)

        // Assert: G now runs to D
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "D"])
        #expect(timeline.end(of: 0, songEnd: 12) == 8)
    }

    @Test func addingAChordSplitsTheOneSoundingOrRenamesAChangeThere() {
        // Arrange
        var timeline = Self.draft

        // Act: Em at 6 (in C), then A at 8.02 (D's start)
        timeline.add(Self.chord("Em"), at: 6)
        timeline.add(Self.chord("A"), at: 8.02)

        // Assert
        #expect(timeline.changes.map(\.chord.symbol) == ["G", "C", "Em", "A"])
        #expect(timeline.changes.map(\.time) == [0, 4, 6, 8])
    }

    @Test func aTimelineSurvivesBeingSavedAndRead() throws {
        // Arrange
        let song = try TemporaryFolder()
        defer { song.remove() }
        var timeline = Self.draft
        timeline.rename(0, to: Self.chord("G7"))

        // Act
        try timeline.save(to: song.url)

        // Assert
        #expect(try ChordTimeline.load(from: song.url) == timeline)
        try ChordTimeline.remove(from: song.url)
        #expect(try ChordTimeline.load(from: song.url) == nil)
    }
}
