import Analysis
import Audio
import Foundation
import Pipeline
import Testing

struct LimiterTests {
    private static let rate = 44_100.0
    private static let ceiling = TruePeak(-1)

    private static func tone(_ frequency: Double, amplitude: Float, seconds: Double = 2) -> [Float]
    {
        (0..<Int(rate * seconds)).map { index -> Float in
            let phase: Double = 2 * .pi * frequency * Double(index) / rate
            return amplitude * Float(sin(phase))
        }
    }

    /// A sine at a quarter of the rate, its samples 45° either side of each
    /// crest, so they read 3 dB under the waveform's peak; faded in and out
    /// over 10 ms, as music starts and ends.
    private static func toneBetweenSamples(amplitude: Double, seconds: Double = 1) -> [Float] {
        let count = Int(rate * seconds)
        let fade = Int(rate / 100)
        return (0..<count).map { index -> Float in
            let edge = min(index, count - 1 - index)
            let level = edge >= fade ? 1 : 0.5 - 0.5 * cos(.pi * Double(edge) / Double(fade))
            return Float(amplitude * level * sin(.pi / 2 * Double(index) + .pi / 4))
        }
    }

    @Test func theLimiterBringsLoudAudioToTheCeiling() throws {
        // Arrange
        let loud = AudioSamples(
            channels: [Self.tone(100, amplitude: 2), Self.tone(150, amplitude: 1.5)],
            sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(loud, ceiling: Self.ceiling)

        // Assert: at the ceiling, not under it
        let peak = try #require(TruePeak(of: limited))
        #expect(peak <= Self.ceiling)
        #expect(peak.value > -1.05)
    }

    /// The tone's samples peak at -3 dBFS, under any sample ceiling near
    /// full scale, while the waveform between them reaches 0 dBTP.
    @Test func theLimiterKeepsPeaksBetweenSamplesUnderTheCeiling() throws {
        // Arrange
        let wave = Self.toneBetweenSamples(amplitude: 1)
        let tone = AudioSamples(channels: [wave, wave], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(tone, ceiling: Self.ceiling)

        // Assert: at the ceiling, not under it
        let peak = try #require(TruePeak(of: limited))
        #expect(peak <= Self.ceiling)
        #expect(peak.value > -1.05)
    }

    /// A loud moment in quiet music is brought down on its own: the gain
    /// comes down before it and recovers after, and the rest plays as it
    /// was.
    @Test func theLimiterLowersOnlyAroundALoudMoment() throws {
        // Arrange: a quiet tone, and 50 ms half a second in about 7 dB
        // over the ceiling
        let quiet = Self.tone(220, amplitude: 0.1, seconds: 1)
        let burst = Self.toneBetweenSamples(amplitude: 2, seconds: 0.05)
        let start = Int(Self.rate / 2)
        var wave = quiet
        for (offset, sample) in burst.enumerated() { wave[start + offset] += sample }
        let audio = AudioSamples(channels: [wave], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(audio, ceiling: Self.ceiling)

        // Assert: the moment is at the ceiling; the audio before the
        // gain comes down (5 ms, and the filter's 12 frames) and after it
        // recovers (50 ms) as it was
        let peak = try #require(TruePeak(of: limited))
        #expect(peak <= Self.ceiling)
        #expect(peak.value > -1.05)
        let before = start - Int(Self.rate * 0.006)
        let after = start + burst.count + Int(Self.rate * 0.051)
        #expect(limited.channels[0][..<before] == wave[..<before])
        #expect(limited.channels[0][after...] == wave[after...])
    }

    @Test func theLimiterLeavesQuietAudioAlone() {
        // Arrange
        let quiet = AudioSamples(channels: [Self.tone(100, amplitude: 0.5)], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(quiet, ceiling: Self.ceiling)

        // Assert
        #expect(limited.channels == quiet.channels)
    }
}
