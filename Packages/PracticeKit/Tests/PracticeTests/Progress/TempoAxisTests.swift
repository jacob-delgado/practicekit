import Practice
import Testing

/// The tempo chart's axis: a floor below the slowest point or well below
/// full speed, and headroom above, so a 1 BPM wobble can't fill the plot.
struct TempoAxisTests {
    @Test(arguments: [
        (bpms: [55, 60, 76], fullSpeed: 76, domain: 50...81),
        (bpms: [75, 76], fullSpeed: 76, domain: 60...81),
        (bpms: [70, 90], fullSpeed: 76, domain: 60...95),
    ])
    func fromBelowTheSlowestOrMostOfFullSpeedToAboveTheFastest(
        bpms: [Int], fullSpeed: Int, domain: ClosedRange<Int>
    ) {
        // Act
        let axis = TempoAxis.domain(bpms: bpms, fullSpeedBPM: fullSpeed)

        // Assert: the lower of the slowest and 80% of full speed, rounded
        // down to 10, to the higher of full speed and the fastest, plus 5
        #expect(axis == domain)
    }

    @Test func withoutAFullSpeedTheAxisFollowsThePoints() {
        // Act
        let axis = TempoAxis.domain(bpms: [72, 74], fullSpeedBPM: nil)

        // Assert
        #expect(axis == 70...79)
    }

    @Test func nothingToChartHasNoAxis() {
        // Act & Assert
        #expect(TempoAxis.domain(bpms: [], fullSpeedBPM: nil) == nil)
    }
}
