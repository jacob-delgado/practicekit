import Foundation
import Practice
import PracticeVocabulary
import Testing
import Theory

struct PracticeStepItemTests {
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
    func eachStepWorksOnItsItem(step: PracticeStep, expected: PracticeItem?) {
        // Act: A minor next on the path, and Song B to review
        let item = step.item(
            pathScale: Self.aMinor, review: ReviewTarget(path: "Song B", kind: .review))

        // Assert
        #expect(item == expected)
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
}
