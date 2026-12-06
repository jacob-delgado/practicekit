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

    @Test func itSaysHowFarIntoTheLoopItIsOnlyWhilePlaying() throws {
        // Arrange
        let player = BackingPlayer(silent: true)
        let samples = Drone.samples(rootHertz: 110, sampleRate: player.rate, seconds: 1)
        let before = player.framesIntoLoop

        // Act
        try player.loop(samples)
        let playing = player.framesIntoLoop
        player.stop()

        // Assert
        #expect(before == nil)
        #expect(playing.map { (0..<samples.count).contains($0) } == true)
        #expect(player.framesIntoLoop == nil)
    }
}
