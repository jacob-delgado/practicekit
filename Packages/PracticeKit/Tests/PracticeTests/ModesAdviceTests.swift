import Practice
import Testing
import Theory

struct ModesAdviceTests {
    private static let keysDone = Set(TheoryLesson.keys.map(\.id))
    private static let allScales = Set(ScalePath.modesFoundations.map(\.id))

    @Test func theModesLessonsAdviseWhatIsLeftBeforeThem() {
        // Act
        let advice = TheoryLesson.modesAdvice(
            done: [], passedScales: [ScalePath.modesFoundations[0].id])

        // Assert
        #expect(
            advice
                == "Best after the Keys lessons and five scales. Done: A minor pentatonic (position 1). Still to do: the Keys lessons, G major pentatonic (position 1), G major (open position), A natural minor (position 1) and C major (position 1). You can start the modes now; this is only advice."
        )
    }

    @Test func withTheKeysDoneEachScaleIsNamedOnce() {
        // Act
        let advice = TheoryLesson.modesAdvice(done: Self.keysDone, passedScales: [])

        // Assert
        #expect(
            advice
                == "Best after the Keys lessons and five scales. Done: the Keys lessons. Still to do: A minor pentatonic (position 1), G major pentatonic (position 1), G major (open position), A natural minor (position 1) and C major (position 1). You can start the modes now; this is only advice."
        )
    }

    @Test func withNothingDoneTheAdviceNamesEachOnce() {
        // Act
        let advice = TheoryLesson.modesAdvice(done: [], passedScales: [])

        // Assert
        #expect(
            advice
                == "Best after the Keys lessons, A minor pentatonic (position 1), G major pentatonic (position 1), G major (open position), A natural minor (position 1) and C major (position 1). You can start the modes now; this is only advice."
        )
    }

    @Test func whereRoomIsShortTheAdviceNamesOnlyWhatIsLeft() {
        // Act
        let advice = TheoryLesson.modesStillToDo(
            done: Self.keysDone, passedScales: Set(ScalePath.modesFoundations.prefix(2).map(\.id)))

        // Assert
        #expect(
            advice
                == "Modes are best after: G major (open position), A natural minor (position 1) and C major (position 1)."
        )
        #expect(
            TheoryLesson.modesStillToDo(done: Self.keysDone, passedScales: Self.allScales) == nil)
    }

    @Test func theKeysLessonsAloneAreLeft() {
        // Act
        let advice = TheoryLesson.modesAdvice(
            done: Set(TheoryLesson.keys.dropLast().map(\.id)), passedScales: Self.allScales)

        // Assert
        #expect(
            advice
                == "Best after the Keys lessons and five scales. Done: the five scales. Still to do: the Keys lessons. You can start the modes now; this is only advice."
        )
    }

    @Test func nothingIsAdvisedOnceAllAreDone() {
        // Act & Assert
        #expect(TheoryLesson.modesAdvice(done: Self.keysDone, passedScales: Self.allScales) == nil)
    }

    @Test func theModesAreBuiltFromScalesOnThePath() {
        // Act
        let titles = ScalePath.modesFoundations.map(\.title)

        // Assert: the pentatonic boxes, then the major or minor each of the
        // path's modes changes a note of, all on the path, so passing them
        // there counts
        #expect(
            titles == [
                "A minor pentatonic, position 1", "G major pentatonic, position 1",
                "G major, open position", "A natural minor, position 1", "C major, position 1",
            ])
        #expect(ScalePath.modesFoundations.allSatisfy(ScalePath.beginner.contains))
    }
}
