import Analysis
import Audio
import Testing

struct TempoTests {
    @Test(arguments: [123.0, 90.0, 150.0, 72.0])
    func findsTheTempoOfAClickTrack(bpm: Double) throws {
        // Arrange
        let track = MusicSignals.clicks(bpm: bpm)

        // Act
        let tempo = try #require(Tempo.estimate(of: track))

        // Assert: within 1 BPM, and not halved or doubled
        #expect(abs(tempo - bpm) <= 1)
    }

    @Test func silenceHasNoTempo() {
        // Arrange
        let silence = Signals.silence(seconds: 10)

        // Act
        let tempo = Tempo.estimate(of: silence)

        // Assert
        #expect(tempo == nil)
    }

    @Test func aSteadyToneHasNoTempo() {
        // Arrange: no onsets at all
        let tone = Signals.sine(frequency: 440, levelDBFS: -12, seconds: 10, sampleRate: 44_100)

        // Act
        let tempo = Tempo.estimate(of: tone)

        // Assert
        #expect(tempo == nil)
    }
}
