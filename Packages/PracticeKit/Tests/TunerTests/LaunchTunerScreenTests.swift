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

    @Test func inTuneGoesOnToPlayRecordingTheGuitarTuned() throws {
        // Arrange
        var screen = LaunchTunerScreen.showing

        // Act
        try screen.inTune()

        // Assert
        #expect(screen == .left(.toPlay(recordsTheGuitarTuned: true)))
    }

    @Test func skipGoesOnToPlayWithoutRecordingTheGuitarTuned() throws {
        // Arrange
        var screen = LaunchTunerScreen.showing

        // Act
        try screen.skipped()

        // Assert
        #expect(screen == .left(.toPlay(recordsTheGuitarTuned: false)))
    }

    @Test func ownTunerSaysWhereToTurnItBackOnThenGoesOnToPlay() throws {
        // Arrange
        var screen = LaunchTunerScreen.showing

        // Act: the button
        try screen.usingOwnTuner()

        // Assert: still filling the window while it says so
        #expect(screen == .sayingWhereToTurnItBackOn)
        #expect(screen.isShown)

        // Act: the words read
        try screen.toldWhereToTurnItBackOn()

        // Assert: on to Play
        #expect(screen == .left(.toPlay(recordsTheGuitarTuned: false)))
    }

    @Test(arguments: [LaunchTunerScreen.showing, .sayingWhereToTurnItBackOn])
    func aScreenChosenLeavesTheTunerForIt(shown: LaunchTunerScreen) {
        // Arrange
        var screen = shown

        // Act
        screen.screenChosen()

        // Assert
        #expect(screen == .left(.forAScreen))
        #expect(!screen.isShown)
    }

    @Test(arguments: [
        LaunchTunerScreen.notShown, .left(.forAScreen), .left(.toPlay(recordsTheGuitarTuned: true)),
    ])
    func aScreenChosenWithNoTunerShowingChangesNothing(before: LaunchTunerScreen) {
        // Arrange
        var screen = before

        // Act
        screen.screenChosen()

        // Assert: how it was left stays as it was
        #expect(screen == before)
    }

    @Test(arguments: [LaunchTunerScreen.notShown, .left(.forAScreen), .sayingWhereToTurnItBackOn])
    func theTunersButtonsDoNothingOffIt(before: LaunchTunerScreen) {
        // Arrange
        var screen = before

        // Act & Assert
        #expect(throws: LaunchTunerScreen.Refusal.notShowing) { try screen.inTune() }
        #expect(throws: LaunchTunerScreen.Refusal.notShowing) { try screen.skipped() }
        #expect(throws: LaunchTunerScreen.Refusal.notShowing) { try screen.usingOwnTuner() }

        // Assert: refused, it stays as it was
        #expect(screen == before)
    }

    @Test func theWordsOnTheOwnTunerAreAnsweredOnlyWhileShown() {
        // Arrange
        var screen = LaunchTunerScreen.showing

        // Act & Assert
        #expect(throws: LaunchTunerScreen.Refusal.notSayingWhereToTurnItBackOn) {
            try screen.toldWhereToTurnItBackOn()
        }

        // Assert: still showing
        #expect(screen == .showing)
    }
}
