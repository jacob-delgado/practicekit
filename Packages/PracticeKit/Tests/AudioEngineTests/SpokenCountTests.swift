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

/// The words rendered by the system's speech synthesizer, as the spoken
/// count is first chosen.
@MainActor
struct SpokenCountRenderTests {
    @Test func theWordsAreRenderedAndSpokenOnTheBeat() async throws {
        // Arrange
        let metronome = try MetronomePlayer(output: .offline)
        var settings = MetronomeSettings()
        settings.sound = .spoken
        settings.volume = 1
        metronome.settings = settings

        // Act
        let words = try #require(await SpokenCount.render(sampleRate: metronome.sampleRate))
        metronome.use(words)
        metronome.start()
        let samples = try metronome.renderOffline(frames: 4_800)

        // Assert: "one" heard from the beat, trimmed to start on it, and
        // after a click would have died away: a word lasts longer
        #expect(samples.prefix(480).contains { abs($0) > 0.01 }, "heard from the beat")
        #expect(
            samples[2_400..<4_800].contains { abs($0) > 0.01 }, "a word, past a click's tail")
    }
}
