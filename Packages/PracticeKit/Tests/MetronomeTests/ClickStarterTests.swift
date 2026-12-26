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

    /// The trainer's runs are played after the person starts the click;
    /// a click given back or let go comes after a run instead.
    @Test(arguments: [
        (ClickStarter.step, true),
        (.leadIn, true),
        (.person, true),
        (.soundGivingItBack, false),
        (.songLettingGo, false),
    ])
    func everyStartButAClickGivenBackOrLetGoCountsInATrainersRun(
        starter: ClickStarter, counts: Bool
    ) {
        // Act
        let countsIn = starter.countsInATrainersRun

        // Assert
        #expect(countsIn == counts)
    }
}
