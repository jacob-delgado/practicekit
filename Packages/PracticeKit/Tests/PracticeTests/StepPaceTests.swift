import Practice
import Testing

struct StepPaceTests {
    @Test func tuningFiveSecondsOverTwoMinutesIsStillOnTime() {
        // Act & Assert: 2:05 against 2:00 is within 15 seconds
        #expect(StepPace.of(planned: 120, actual: 125) == .onTime)
    }

    @Test func wellPastThePlanIsOver() {
        // Act & Assert
        #expect(StepPace.of(planned: 120, actual: 150) == .over)
    }

    @Test func wellShortOfThePlanIsEarly() {
        // Act & Assert
        #expect(StepPace.of(planned: 120, actual: 60) == .early)
    }

    @Test func longStepsGetATenthAsTolerance() {
        // Act & Assert: 10 minutes planned, a minute either side is on time
        #expect(StepPace.of(planned: 600, actual: 655) == .onTime)
        #expect(StepPace.of(planned: 600, actual: 665) == .over)
    }
}
