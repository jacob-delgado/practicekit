import AudioEngine
import Metronome
import Testing

@MainActor
struct SpokenWordsInThePlayerTests {
    @Test func wordsHandedToThePlayerAreSpokenOnTheBeat() throws {
        // Arrange: a running metronome given nine short "words"
        let metronome = try MetronomePlayer(output: .offline)
        let words = try #require(
            SpokenWords((1...9).map { [Float](repeating: Float($0) / 10, count: 100) }))
        var settings = MetronomeSettings()
        settings.sound = .spoken
        settings.volume = 1
        metronome.settings = settings
        metronome.use(words)

        // Act
        metronome.start()
        let samples = try metronome.renderOffline(frames: 4_800)

        // Assert: "one", not the click
        #expect(metronome.hasSpokenWords)
        #expect(abs(samples[0] - 0.1) < 1e-6)
    }
}
