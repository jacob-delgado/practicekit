import Practice
import Testing

struct RepCoachTests {
    @Test func aSongItemStartsWithItsColdRun() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: true)

        // Act
        coach.record(.miss)

        // Assert
        #expect(coach.coldRun == .miss)
        #expect(coach.streak == 0 && coach.reps.isEmpty)
        #expect(!coach.awaitsColdRun)
    }

    @Test func fiveCleanInARowPasses() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: false)

        // Act
        for _ in 1...5 { coach.record(.clean) }

        // Assert
        #expect(coach.hasPassed)
        #expect(coach.streak == 5)
    }

    @Test func aMissStartsTheCountAgain() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...4 { coach.record(.clean) }

        // Act
        coach.record(.miss)

        // Assert
        #expect(coach.streak == 0)
        #expect(coach.bestStreak == 4)
        #expect(!coach.hasPassed)
    }

    @Test func threeMissesInARowBringHelpUntilItIsTaken() {
        // Arrange
        var coach = RepCoach(startsWithColdRun: false)
        for _ in 1...3 { coach.record(.miss) }
        let offered = coach.needsHelp

        // Act
        coach.dismissHelp()

        // Assert
        #expect(offered)
        #expect(!coach.needsHelp)
    }

    @Test func theTeachersRulesChangeWhatPasses() {
        // Arrange
        var rules = PracticeRules()
        rules.cleanToPass = 3
        var coach = RepCoach(rules: rules, startsWithColdRun: false)

        // Act
        for _ in 1...3 { coach.record(.clean) }

        // Assert
        #expect(coach.hasPassed)
        #expect(coach.target == 3)
    }
}
