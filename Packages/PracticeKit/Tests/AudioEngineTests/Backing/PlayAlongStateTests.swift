import AudioEngine
import Testing

/// What plays along on Play: playing, stopped, or unable to start.
struct PlayAlongStateTests {
    @Test(arguments: [PlayAlongState.stopped, .playing, .couldNotStart])
    func aStartThatReachesTheOutputPlays(state: PlayAlongState) {
        // Arrange
        var started = state

        // Act
        started.started()

        // Assert
        #expect(started == .playing)
        #expect(started.isPlaying)
    }

    @Test(arguments: [PlayAlongState.stopped, .playing, .couldNotStart])
    func aStartThatFailsSaysSo(state: PlayAlongState) {
        // Arrange
        var failed = state

        // Act
        failed.startFailed()

        // Assert
        #expect(failed == .couldNotStart)
        #expect(!failed.isPlaying)
    }

    @Test func stoppingStopsWhatPlays() {
        // Arrange
        var state = PlayAlongState.playing

        // Act
        state.stop()

        // Assert
        #expect(state == .stopped)
    }

    @Test func stoppingAfterAFailedStartSaysNothingMoreOfIt() {
        // Arrange: the drone couldn't reach the speakers
        var state = PlayAlongState.couldNotStart

        // Act: a groove chosen instead, or Play left
        state.stop()

        // Assert: no old failure under the new choice
        #expect(state == .stopped)
    }
}
