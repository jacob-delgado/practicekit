import Practice
import Testing
import Theory

struct ModesAdviceTests {
    private static let keysDone = Set(TheoryLesson.keys.map(\.id))
    private static let bothPositions = Set(ScalePath.pentatonicFirstPositions.map(\.id))

    @Test func theModesLessonsAdviseWhatIsLeftBeforeThem() {
        // Act
        let advice = TheoryLesson.modesAdvice(
            done: [], passedScales: [ScalePath.pentatonicFirstPositions[0].id])

        // Assert
        #expect(
            advice
                == "Best after the Keys lessons and position 1 of both pentatonic scales. Still to do: the Keys lessons and G major pentatonic position 1."
        )
    }

    @Test func theKeysLessonsAloneAreLeft() {
        // Act
        let advice = TheoryLesson.modesAdvice(
            done: Set(TheoryLesson.keys.dropLast().map(\.id)), passedScales: Self.bothPositions)

        // Assert
        #expect(advice?.hasSuffix("Still to do: the Keys lessons.") == true)
    }

    @Test func nothingIsAdvisedOnceAllAreDone() {
        // Act & Assert
        #expect(
            TheoryLesson.modesAdvice(done: Self.keysDone, passedScales: Self.bothPositions) == nil)
    }

    @Test func theTwoPositionsAreTheFirstPentatonicBoxesOnThePath() {
        // Act
        let titles = ScalePath.pentatonicFirstPositions.map(\.title)

        // Assert: both on the path, so passing them there counts
        #expect(titles == ["A minor pentatonic, position 1", "G major pentatonic, position 1"])
        #expect(ScalePath.pentatonicFirstPositions.allSatisfy(ScalePath.beginner.contains))
    }
}
