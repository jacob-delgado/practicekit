import Metronome
import Testing

struct ClickStarterTests {
    /// A step's run is counted in by the step's own start or a lead-in;
    /// any other start may come just after a run, whose mark it takes.
    @Test(arguments: [
        (ClickStarter.step, true),
        (.leadIn, true),
        (.person, false),
        (.soundGivingItBack, false),
        (.songLettingGo, false),
    ])
    func onlyTheStepsOwnStartOrALeadInCountsInAStepsRun(starter: ClickStarter, counts: Bool) {
        // Act
        let countsIn = starter.countsInAStepsRun

        // Assert
        #expect(countsIn == counts)
    }
}
