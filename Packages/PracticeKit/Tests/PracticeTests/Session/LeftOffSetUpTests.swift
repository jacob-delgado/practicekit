import Practice
import Testing

/// The step's song set to the tempo it was left off at, once a step.
struct LeftOffSetUpTests {
    @Test func theFirstPlayerToShowTheSongSetsItsTempo() {
        // Arrange
        var setUp = LeftOffSetUp.due

        // Act
        let tempo = setUp.playerShown(asking: 72)

        // Assert
        #expect(tempo == 72)
        #expect(setUp == .done)
    }

    @Test func comingBackToTheSongLeavesTheTempoChosenSince() {
        // Arrange: set to 72 as the step began
        var setUp = LeftOffSetUp.due
        _ = setUp.playerShown(asking: 72)

        // Act: the song shown again, by a player opened on coming back
        let tempo = setUp.playerShown(asking: 72)

        // Assert
        #expect(tempo == nil)
    }

    @Test func aTempoNotYetKnownIsSetOnceItIs() {
        // Arrange: shown before the song's full speed is known, which the
        // tempo asked for waits on
        var setUp = LeftOffSetUp.due
        let unknown = setUp.playerShown(asking: nil)

        // Act
        let tempo = setUp.playerShown(asking: 72)

        // Assert
        #expect(unknown == nil)
        #expect(tempo == 72)
    }
}
