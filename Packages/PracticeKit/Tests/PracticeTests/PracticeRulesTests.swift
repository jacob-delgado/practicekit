import Practice
import PracticeVocabulary
import Testing

struct PracticeRulesTests {
    @Test(arguments: [
        (fullSpeed: 100, down: 10, up: 5), (fullSpeed: 92, down: 9, up: 5),
        (fullSpeed: 184, down: 18, up: 9), (fullSpeed: 60, down: 6, up: 3),
        (fullSpeed: 12, down: 1, up: 1),
    ])
    func onASongATempoStepIsAShareOfItsFullSpeed(fullSpeed: Int, down: Int, up: Int) {
        // Arrange
        let rules = PracticeRules()

        // Act
        let steps = (
            down: rules.tempoDown(forFullSpeed: fullSpeed),
            up: rules.tempoUp(forFullSpeed: fullSpeed)
        )

        // Assert: the rules' BPM at 100, at least 1
        #expect(steps == (down: down, up: up))
    }

    @Test func toTheClickATempoStepIsTheRulesBPM() {
        // Arrange
        let rules = PracticeRules()

        // Act
        let steps = (down: rules.tempoDown(forFullSpeed: nil), up: rules.tempoUp(forFullSpeed: nil))

        // Assert
        #expect(steps == (down: 10, up: 5))
    }

    @Test func theCoachesAndTheRulesPassAtTheMethodsOneCount() {
        // Arrange
        let count = PracticeMethod.cleanInARow
        var coach = RepCoach(startsWithColdRun: false)
        var gate = GateCoach(gate: [.oneNotePerClick], passed: [])

        // Act
        for _ in 1..<count { coach.record(.clean) }
        let passedOneShort = coach.hasPassed
        coach.record(.clean)
        for _ in 1...count { gate.record(.clean, tempoBPM: 80) }

        // Assert
        #expect(PracticeRules().cleanToPass == count)
        #expect(!passedOneShort && coach.hasPassed && coach.target == count)
        #expect(gate.isPassed && gate.target == count)
        #expect(!PracticeProgress.passed(Array(repeating: true, count: count - 1)))
        #expect(PracticeProgress.passed(Array(repeating: true, count: count)))
    }
}
