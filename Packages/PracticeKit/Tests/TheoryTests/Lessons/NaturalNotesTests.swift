import Testing
import Theory

/// Lesson 1's neck: the natural notes, E–F and B–C marked as half steps.
struct NaturalNotesTests {
    @Test func theFirstLessonDrawsTheNaturalNotes() throws {
        // Act
        let first = try #require(TheoryLesson.keys.first)

        // Assert
        #expect(first.figure == .naturalNotes)
        #expect(TheoryLesson.keys.dropFirst().allSatisfy { $0.figure != .naturalNotes })
    }

    @Test func theLowEStringRunsTheLettersToFret12() {
        // Act
        let lowE = NaturalNotes.onTheNeck.filter { $0.string == 6 }

        // Assert: E F G A B C D E, frets 0 1 3 5 7 8 10 12
        #expect(lowE.map(\.fret) == [0, 1, 3, 5, 7, 8, 10, 12])
        #expect(lowE.map(NaturalNotes.name) == ["E", "F", "G", "A", "B", "C", "D", "E"])
    }

    @Test(arguments: [
        (FretNote(string: 6, fret: 0, finger: nil), true),
        (FretNote(string: 6, fret: 1, finger: nil), true),
        (FretNote(string: 5, fret: 2, finger: nil), true),
        (FretNote(string: 5, fret: 3, finger: nil), true),
        (FretNote(string: 6, fret: 3, finger: nil), false),
        (FretNote(string: 5, fret: 0, finger: nil), false),
    ])
    func eFBAndCAreMarkedAsHalfSteps(_ note: FretNote, isHalfStep: Bool) {
        // Act & Assert
        #expect(NaturalNotes.isHalfStep(note) == isHalfStep)
    }

    @Test func everyStringHasItsNaturalNotesAndNoOthers() {
        // Act
        let notes = NaturalNotes.onTheNeck

        // Assert: 7 letters in 12 frets, and the open string again at 12
        for string in 1...6 {
            #expect(notes.filter { $0.string == string }.count == 8)
        }
        #expect(notes.allSatisfy { NaturalNotes.name(of: $0).count == 1 })
    }
}
