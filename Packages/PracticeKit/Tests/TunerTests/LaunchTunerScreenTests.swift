import Testing
import Tuner

/// The tuner the first window of a launch opens on: when it shows, and
/// each way past it.
struct LaunchTunerScreenTests {
    @Test(arguments: [(true, true), (true, false), (false, true), (false, false)])
    func onlyTheFirstWindowOfALaunchOpensOnTheTunerIfAsked(first: Bool, opensOnTuner: Bool) {
        // Act
        let screen = LaunchTunerScreen(firstWindowThisLaunch: first, opensOnTuner: opensOnTuner)

        // Assert
        #expect(screen == (first && opensOnTuner ? .showing : .notShown))
    }

    @Test func inTuneGoesOnToPlayThroughTheRig() throws {
        // Act
        let screen = try LaunchTunerScreen.showing.inTune()

        // Assert
        #expect(screen == .left(.toPlay(startsPlaying: true)))
    }

    @Test func skipGoesOnToPlayWithTheRigOff() throws {
        // Act
        let screen = try LaunchTunerScreen.showing.skipped()

        // Assert
        #expect(screen == .left(.toPlay(startsPlaying: false)))
    }

    @Test func ownTunerSaysWhereToTurnItBackOnThenGoesOnToPlay() throws {
        // Act: the button, then the words read
        let saying = try LaunchTunerScreen.showing.usingOwnTuner()
        let left = try saying.toldWhereToTurnItBackOn()

        // Assert: still filling the window while it says so
        #expect(saying == .sayingWhereToTurnItBackOn)
        #expect(saying.isShown)
        #expect(left == .left(.toPlay(startsPlaying: false)))
    }

    @Test(arguments: [LaunchTunerScreen.showing, .sayingWhereToTurnItBackOn])
    func aScreenChosenLeavesTheTunerForIt(screen: LaunchTunerScreen) {
        // Act
        let chosen = screen.screenChosen()

        // Assert
        #expect(chosen == .left(.forAScreen))
        #expect(!chosen.isShown)
    }

    @Test(arguments: [
        LaunchTunerScreen.notShown, .left(.forAScreen), .left(.toPlay(startsPlaying: true)),
    ])
    func aScreenChosenWithNoTunerShowingChangesNothing(screen: LaunchTunerScreen) {
        // Act
        let chosen = screen.screenChosen()

        // Assert: how it was left stays as it was
        #expect(chosen == screen)
    }

    @Test(arguments: [LaunchTunerScreen.notShown, .left(.forAScreen), .sayingWhereToTurnItBackOn])
    func theTunersButtonsDoNothingOffIt(screen: LaunchTunerScreen) {
        // Act & Assert
        #expect(throws: LaunchTunerScreen.Refusal.notShowing) { try screen.inTune() }
        #expect(throws: LaunchTunerScreen.Refusal.notShowing) { try screen.skipped() }
        #expect(throws: LaunchTunerScreen.Refusal.notShowing) { try screen.usingOwnTuner() }
    }

    @Test func theWordsOnTheOwnTunerAreAnsweredOnlyWhileShown() {
        // Act & Assert
        #expect(throws: LaunchTunerScreen.Refusal.notSayingWhereToTurnItBackOn) {
            try LaunchTunerScreen.showing.toldWhereToTurnItBackOn()
        }
    }
}
