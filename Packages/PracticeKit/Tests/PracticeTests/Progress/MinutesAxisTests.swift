import Practice
import Testing

/// The minutes chart's axis: room above the tallest bar or plan for the
/// note a pointed-at day shows at the plot's top, in a few round steps.
struct MinutesAxisTests {
    @Test(arguments: [
        (highest: 5.0, top: 6, step: 2),
        (highest: 6.0, top: 8, step: 2),
        (highest: 25.0, top: 30, step: 10),
        (highest: 40.0, top: 60, step: 15),
        (highest: 90.0, top: 120, step: 30),
    ])
    func theTopIsAGridlineAtLeastHalfAStepAboveTheMost(highest: Double, top: Int, step: Int) {
        // Act
        let axis = MinutesAxis(highest: highest)

        // Assert: the fewest round steps to keep to four, the top the
        // first gridline half a step or more above the most minutes
        #expect(axis == MinutesAxis(top: top, step: step))
    }

    @Test func noMinutesStillHaveAnAxis() {
        // Act
        let axis = MinutesAxis(highest: 0)

        // Assert
        #expect(axis == MinutesAxis(top: 1, step: 1))
    }
}
