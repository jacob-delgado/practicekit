import Metronome
import Testing

/// The tempo a rep in a session step is kept with: the click heard, or
/// the song's as it played in the step, until the rep is marked.
struct TempoHeardTests {
    @Test func aRepMarkedAfterTheSongPausedKeepsTheSongsTempo() {
        // Arrange: the step's click, then the song played in the step
        var tempo = TempoHeard()
        tempo.hear(.metronome(bpm: 80))
        tempo.hear(.songPlaying(bpm: 92))

        // Act: paused, to mark the rep, the step's click back
        tempo.hear(.metronome(bpm: 80))

        // Assert
        #expect(tempo.forARep == 92)
    }

    @Test func afterARepTheClickHeardIsKeptAgain() {
        // Arrange
        var tempo = TempoHeard()
        tempo.hear(.songPlaying(bpm: 92))
        tempo.hear(.metronome(bpm: 80))

        // Act
        tempo.repMarked()

        // Assert
        #expect(tempo.forARep == 80)
    }

    @Test func aNewStepForgetsTheSongPlayed() {
        // Arrange: the song played, then the next step's click
        var tempo = TempoHeard()
        tempo.hear(.songPlaying(bpm: 92))
        tempo.hear(.metronome(bpm: 60))

        // Act
        tempo.stepChanged()

        // Assert
        #expect(tempo.forARep == 60)
    }

    @Test func withNoSongPlayedTheClickHeardNowIsKept() {
        // Arrange
        var tempo = TempoHeard()
        tempo.hear(.metronome(bpm: 60))

        // Act
        tempo.hear(.metronome(bpm: 80))

        // Assert
        #expect(tempo.forARep == 80)
    }

    @Test func whileTheSongPlaysItsTempoAtItsSpeedNowIsKept() {
        // Arrange
        var tempo = TempoHeard()
        tempo.hear(.songPlaying(bpm: 92))

        // Act: faster
        tempo.hear(.songPlaying(bpm: 97))

        // Assert
        #expect(tempo.forARep == 97)
    }
}
