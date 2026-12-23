import Practice
import Testing

/// Minutes practiced against those planned, said so they can't read as a
/// share: "40 of 25" read as forty out of twenty-five.
struct MinutesAgainstPlanTests {
    @Test(arguments: [
        (practiced: 12, planned: 15, words: "12 of 15 min planned"),
        (practiced: 15, planned: 15, words: "15 of 15 min planned"),
    ])
    func upToThePlanTheyAreSaidOfIt(practiced: Int, planned: Int, words: String) {
        // Act
        let said = MinutesAgainstPlan.words(practiced: practiced, planned: planned)

        // Assert
        #expect(said == words)
    }

    @Test func pastThePlanTheMinutesComeFirstAndThePlanAfter() {
        // Act
        let said = MinutesAgainstPlan.words(practiced: 40, planned: 25)

        // Assert
        #expect(said == "40 min, 25 planned")
    }

    @Test func withNoPlanTheyAreSaidAlone() {
        // Act
        let said = MinutesAgainstPlan.words(practiced: 12, planned: 0)

        // Assert
        #expect(said == "12 min, none planned")
    }
}
