import Practice
import Testing

/// What each step has set up once, as a player first shows its song.
struct StepSetUpsTests {
    @Test func theFirstPlayerToShowTheSongSetsItsTempo() {
        // Arrange
        var setUps = StepSetUps()

        // Act
        let tempo = setUps.takeLeftOffTempo(72, onStep: 2)

        // Assert
        #expect(tempo == 72)
    }

    @Test func comingBackToTheSongLeavesTheTempoChosenSince() {
        // Arrange: set to 72 as the step began
        var setUps = StepSetUps()
        _ = setUps.takeLeftOffTempo(72, onStep: 2)

        // Act: the song shown again, by a player opened on coming back
        let tempo = setUps.takeLeftOffTempo(72, onStep: 2)

        // Assert
        #expect(tempo == nil)
    }

    @Test func aTempoNotYetKnownIsSetOnceItIs() {
        // Arrange: shown before the song's full speed is known, which the
        // tempo asked for waits on
        var setUps = StepSetUps()
        let unknown = setUps.takeLeftOffTempo(nil, onStep: 2)

        // Act
        let tempo = setUps.takeLeftOffTempo(72, onStep: 2)

        // Assert
        #expect(unknown == nil)
        #expect(tempo == 72)
    }

    @Test func eachStepSetsItsOwnTempoOnce() {
        // Arrange: the cold run's step set to where the song was left off
        var setUps = StepSetUps()
        _ = setUps.takeLeftOffTempo(72, onStep: 2)

        // Act: a play-through of another song on a later step, then back
        // to the cold run
        let playThrough = setUps.takeLeftOffTempo(80, onStep: 5)
        let backToTheColdRun = setUps.takeLeftOffTempo(72, onStep: 2)

        // Assert
        #expect(playThrough == 80)
        #expect(backToTheColdRun == nil)
    }

    @Test func theColdRunIsSetUpOnceAStep() {
        // Arrange
        var setUps = StepSetUps()

        // Act
        let first = setUps.takeColdRun(onStep: 2)
        let again = setUps.takeColdRun(onStep: 2)

        // Assert: the guitar kept on stays on, coming back
        #expect(first)
        #expect(!again)
    }

    @Test func theColdRunsSetUpLeavesTheTempoToSet() {
        // Arrange
        var setUps = StepSetUps()
        _ = setUps.takeColdRun(onStep: 2)

        // Act
        let tempo = setUps.takeLeftOffTempo(72, onStep: 2)

        // Assert
        #expect(tempo == 72)
    }
}
