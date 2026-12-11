import Testing
import Theory

struct TheoryLessonTests {
    @Test func theKeysChapterComesFirstWithSevenLessons() {
        // Act
        let keys = TheoryLesson.keys

        // Assert
        #expect(keys.map(\.chapter) == Array(repeating: .keys, count: 7))
        #expect(keys[4].title == "Every major key has a relative minor")
        #expect(keys.first?.title == "Notes and half steps")
        #expect(keys.last?.title == "Find any key on the neck")
    }

    @Test(arguments: [0, 4, 7, 11])
    func everyLessonHasItsOwnIDWhateverTheHome(home: Int) {
        // Act
        let modes = TheoryLesson.modes(home: PitchClass(home))
        let ids = (TheoryLesson.keys + modes).map(\.id)

        // Assert: the same IDs on every home, none shared
        #expect(Set(ids).count == 15)
        #expect(modes.map(\.id) == TheoryLesson.modes(home: PitchClass(7)).map(\.id))
        #expect(modes.allSatisfy { $0.chapter == .modes })
    }

    @Test func theFirstLessonNotDoneIsNextAlongThePath() {
        // Arrange: the first two Keys lessons done, and a Modes lesson read ahead
        let path = TheoryLesson.keys + TheoryLesson.modes(home: PitchClass(7))
        let done: Set = [path[0].id, path[1].id, path[9].id]

        // Act
        let statuses = path.map { TheoryLesson.status(of: $0, done: done) }

        // Assert
        #expect(
            statuses == [.done, .done, .next] + Array(repeating: .notStarted, count: 6) + [.done]
                + Array(repeating: .notStarted, count: 5))
    }

    @Test func theModesLessonsComeNextOnceTheKeysAreDone() {
        // Arrange
        let done = Set(TheoryLesson.keys.map(\.id))
        let modes = TheoryLesson.modes(home: PitchClass(2))

        // Act
        let first = TheoryLesson.status(of: modes[0], done: done)

        // Assert
        #expect(first == .next)
    }

    @Test func theIntervalsLessonPlaysAFifthThenAMajorThirdOnTheLowEString() throws {
        // Arrange
        let intervals = try #require(TheoryLesson.keys.first { $0.id == "keys.intervals" })

        // Act
        let hear = try #require(intervals.hear)

        // Assert: open E, fret 7, open E, fret 4
        #expect(hear.label == "Hear a Fifth, Then a Major Third")
        #expect(hear.sound == .melody([40, 47, 40, 44]))
        #expect(intervals.text.contains("2 frets up on the next thinner string"))
    }
}
