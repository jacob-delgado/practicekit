import Practice
import Testing

struct GateCoachTests {
    private static let scale: [GatePart] = [.oneNotePerClick, .twoNotesPerClick, .eyesClosed]
    private static let mode: [GatePart] = [.shape, .sound, .ear]

    @Test func fiveCleanInARowPassTheFirstPartAndTheNextStartsFromNothing() {
        // Arrange
        var coach = GateCoach(gate: Self.scale, passed: [])

        // Act: five clean at 80
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: 80) }

        // Assert: the fifth passed it; two notes a click is next, at none yet
        #expect(coach.target == 5)
        #expect(passed == [nil, nil, nil, nil, .oneNotePerClick])
        #expect(coach.current == .twoNotesPerClick && coach.streak == 0)
    }

    @Test func aMissOrASlowerRunStartsTheCountAgain() {
        // Arrange: three clean at 80
        var coach = GateCoach(gate: Self.scale, passed: [])
        for _ in 1...3 { coach.record(.clean, tempoBPM: 80) }

        // Act & Assert: a miss, then a clean at 75, then one with the click off
        coach.record(.miss, tempoBPM: 80)
        #expect(coach.streak == 0)
        coach.record(.clean, tempoBPM: 80)
        coach.record(.clean, tempoBPM: 75)
        #expect(coach.streak == 0)
        coach.record(.clean, tempoBPM: 80)
        coach.record(.clean, tempoBPM: nil)
        #expect(coach.streak == 0)
    }

    @Test func eachPartCountsAtItsOwnTempo() {
        // Arrange: one note a click passed; two notes a click is at 60
        var coach = GateCoach(gate: Self.scale, passed: [.oneNotePerClick])

        // Act
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: 60) }

        // Assert
        #expect(passed.last == .twoNotesPerClick)
        #expect(coach.current == .eyesClosed)
    }

    @Test func eyesClosedCountsAtAnyTempo() {
        // Arrange
        var coach = GateCoach(gate: Self.scale, passed: [.oneNotePerClick, .twoNotesPerClick])

        // Act
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: nil) }

        // Assert: the gate is passed
        #expect(passed.last == .eyesClosed)
        #expect(coach.current == nil && coach.isPassed)
    }

    @Test func theEarCheckIsLeftToGradeItself() {
        // Arrange: a mode with its shape and sound passed
        var coach = GateCoach(gate: Self.mode, passed: [.shape, .sound])

        // Act
        let passed = coach.record(.clean, tempoBPM: 80)

        // Assert: runs pass nothing; the ear check still wants passing
        #expect(passed == nil && coach.current == nil && !coach.isPassed)
    }

    @Test func aModesShapeCountsFromItsSlowerClick() {
        // Arrange: the shape is one note a click at 80, then two at 60
        var coach = GateCoach(gate: Self.mode, passed: [])

        // Act
        let passed = (1...5).map { _ in coach.record(.clean, tempoBPM: 60) }

        // Assert
        #expect(passed.last == .shape && coach.current == .sound)
    }

    @Test(arguments: [
        (0, "5 clean in a row to go"), (3, "3 clean in a row, 2 to go"),
        (4, "4 clean in a row, 1 to go"),
    ])
    func aPartsCountSaysWhatIsLeft(clean: Int, said: String) {
        // Arrange
        let target = 5

        // Act
        let count = GateCoach.count(clean: clean, of: target)

        // Assert
        #expect(count == said)
    }
}
