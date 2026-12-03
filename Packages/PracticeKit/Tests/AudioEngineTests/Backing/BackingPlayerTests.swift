import AudioEngine
import Testing

@MainActor
struct BackingPlayerTests {
    @Test func aLoopPlaysUntilStopped() throws {
        // Arrange
        let player = BackingPlayer(silent: true)

        // Act
        try player.loop(Drone.samples(rootHertz: 110, sampleRate: player.rate, seconds: 0.1))
        let playing = player.isPlaying
        player.stop()

        // Assert
        #expect(playing)
        #expect(!player.isPlaying)
    }
}
