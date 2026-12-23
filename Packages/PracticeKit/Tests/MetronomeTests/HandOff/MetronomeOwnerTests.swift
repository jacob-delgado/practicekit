import Metronome
import Testing

/// Whose the metronome's click is: the person's or a step's, lent to a
/// sound or not.
struct MetronomeOwnerTests {
    @Test(arguments: [
        (MetronomeOwner.kept(.person), MetronomeOwner.lent(.person)),
        (.kept(.step), .lent(.step)),
        (.lent(.step), .lent(.step)),
    ])
    func aClickLentToASoundStaysWhoseItWas(was: MetronomeOwner, now: MetronomeOwner) {
        // Act
        let owner = was.lent()

        // Assert
        #expect(owner == now)
        #expect(owner.isLent)
    }

    /// Started or stopped by anything, given back, or someone else
    /// chosen: no longer lent, still whose it was.
    @Test(arguments: [
        (MetronomeOwner.lent(.person), MetronomeOwner.kept(.person)),
        (.lent(.step), .kept(.step)),
        (.kept(.step), .kept(.step)),
    ])
    func aClickTakenBackIsWhoseItWas(was: MetronomeOwner, now: MetronomeOwner) {
        // Act
        let owner = was.takenBack()

        // Assert
        #expect(owner == now)
        #expect(!owner.isLent)
    }

    /// A step that started the metronome has it, lent or not; one that
    /// started nothing leaves it whose it was, a step before it's too.
    @Test(arguments: [
        (
            MetronomeOwner.kept(.person), ClickHandOff.StepClick.metronome,
            MetronomeOwner.kept(.step)
        ),
        (.lent(.person), .metronome, .kept(.step)),
        (.kept(.person), .none, .kept(.person)),
        (.kept(.step), .none, .kept(.step)),
    ])
    func aStepHasTheClickItStarted(
        was: MetronomeOwner, started: ClickHandOff.StepClick, now: MetronomeOwner
    ) {
        // Act
        let owner = was.stepBegan(started: started)

        // Assert
        #expect(owner == now)
    }

    /// The steps' end stops the click a step started, lent or not, and
    /// the person has the click from then, nothing lent.
    @Test(arguments: [
        (MetronomeOwner.kept(.step), ClickHandOff.StepClick.metronome),
        (.lent(.step), .metronome),
        (.kept(.person), .none),
        (.lent(.person), .none),
    ])
    func theStepsEndStopOnlyAStepsClick(was: MetronomeOwner, stops: ClickHandOff.StepClick) {
        // Act
        let started = was.startedByAStep
        let owner = was.stepsEnded()

        // Assert
        #expect(started == stops)
        #expect(owner == .kept(.person))
    }
}
