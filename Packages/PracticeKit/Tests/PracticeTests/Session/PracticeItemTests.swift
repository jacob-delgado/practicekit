import Foundation
import Practice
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
            (.eyesClosed(.part(path: "Song A", verse)), .section(id: "verse-id")),
            (.drill(.scale(.chosen(fMajor))), .scale(id: fMajor.id)),
            (.drill(.scale(.nextOnPath)), .scale(id: aMinor.id)),
            (.drill(.changes(.pair(change))), .change(id: change.id)),
            (.drill(.warmUp), nil),
            (.review, nil),
        ]
    }

    @Test(arguments: try steps())
    func aSavedStepReadsBackAsTheItemItWorkedOn(step: PracticeStep, expected: PracticeItem?) {
        // Arrange: kept as the journal keeps it, A minor next on the path
        let item = step.item(pathScale: Self.aMinor)

        // Act
        let read = PracticeItem(step: step.kind, item: item, songPath: "Song A")

        // Assert
        #expect(read == expected)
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
