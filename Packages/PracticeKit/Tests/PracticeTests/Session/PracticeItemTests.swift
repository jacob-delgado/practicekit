import Foundation
import Practice
import PracticeVocabulary
import Testing
import Theory

struct PracticeItemTests {
    private static let verse = SongFocus.Part(id: "verse-id", name: "Verse", seconds: 0...20)
    private static let fMajor = ScaleStep(Scale(key: PitchClass(5), type: .major), .number(3))
    private static let aMinor = ScaleStep(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))

    /// Each step, and what a goal on it names.
    static func steps() throws -> [(PracticeStep, PracticeItem?)] {
        let change = ChordChange(
            from: try #require(Chord(symbol: "G")), to: try #require(Chord(symbol: "C")))
        return [
            (.song(.whole(path: "Song A")), .song(path: "Song A")),
            (.song(.part(path: "Song A", verse)), .section(id: "verse-id")),
            (.partMissedMost(.part(path: "Song A", verse)), .section(id: "verse-id")),
            (.partMissedMost(.whole(path: "Song A")), .song(path: "Song A")),
            (.eyesClosed(.part(path: "Song A", verse)), .section(id: "verse-id")),
            (.coldRun(.whole(path: "Song A")), .song(path: "Song A")),
            (.coldRun(.part(path: "Song A", verse)), .section(id: "verse-id")),
            (.drill(.scale(.chosen(fMajor))), .scale(id: fMajor.id)),
            (.drill(.scale(.nextOnPath)), .scale(id: aMinor.id)),
            (.scaleFromMemory(.chosen(fMajor)), .scale(id: fMajor.id)),
            (.scaleFromMemory(.nextOnPath), .scale(id: aMinor.id)),
            (.drill(.changes(.pair(change))), .change(id: change.id)),
            (.drill(.warmUp), nil),
            (.review, .song(path: "Song B")),
        ]
    }

    @Test(arguments: try steps())
    func aSavedStepReadsBackAsTheItemItWorkedOn(step: PracticeStep, expected: PracticeItem?) {
        // Arrange: kept as the journal keeps it, A minor next on the path
        // and Song B to review
        let item = step.item(
            pathScale: Self.aMinor, review: ReviewTarget(path: "Song B", kind: .review))

        // Act
        let read = PracticeItem(step: step.kind, item: item, songPath: "Song A")

        // Assert
        #expect(read == expected)
    }

    @Test func aColdRunAloneIsKeptAsASongStep() {
        // Arrange
        let step = PracticeStep.coldRun(.whole(path: "Song A"))

        // Act
        let kind = step.kind

        // Assert: the journal charts and counts its run as a song step's
        #expect(kind == .song)
        #expect(kind.chartsRuns && kind.startsWithColdRun)
        #expect(step.song == .whole(path: "Song A"))
    }

    @Test func aReviewOfAScaleSavedBeforeReviewsWereSongsReadsBackAsTheScale() {
        // Arrange
        let item = PracticeItem.scale(id: Self.fMajor.id).key

        // Act
        let read = PracticeItem(step: .review, item: item, songPath: "Song A")

        // Assert
        #expect(read == .scale(id: Self.fMajor.id))
    }

    @Test(arguments: [
        PracticeItem.song(path: "AC:DC/Back in Black"), .section(id: "verse-id"),
        .scale(id: "F-major-3"), .change(id: "G→C"),
    ])
    func anItemsKeyNamesIt(item: PracticeItem) {
        // Act
        let read = PracticeItem(key: item.key)

        // Assert
        #expect(read == item)
    }

    @Test func aKeyThatNamesNoItemReadsAsNone() {
        // Act & Assert
        #expect(PracticeItem(key: "lesson:Tuesday") == nil)
        #expect(PracticeItem(key: "no colon") == nil)
    }
}
