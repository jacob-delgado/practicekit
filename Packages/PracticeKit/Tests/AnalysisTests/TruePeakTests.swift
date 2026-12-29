import Analysis
import Audio
import Foundation
import Testing

/// True peak as ITU-R BS.1770-4 (Annex 2) measures it, on tones whose
/// waveform's peak is known: a sine's amplitude, wherever its samples fall.
struct TruePeakTests {
    /// A sine of `amplitude` at `frequency` Hz, starting `phaseDegrees` into
    /// its cycle, faded in and out over 10 ms, as music starts and ends: a
    /// sound that starts at full level steps up from silence, and the
    /// waveform rebuilt from that step rises past the sine.
    private static func tone(
        _ frequency: Double, amplitude: Double, phaseDegrees: Double = 0,
        sampleRate: Double = 44_100, channels: Int = 2
    ) -> AudioSamples {
        let count = Int(sampleRate / 2)
        let fade = Int(sampleRate / 100)
        let wave = (0..<count).map { index -> Float in
            let edge = min(index, count - 1 - index)
            let level = edge >= fade ? 1 : 0.5 - 0.5 * cos(.pi * Double(edge) / Double(fade))
            let phase = 2 * .pi * frequency * Double(index) / sampleRate + phaseDegrees * .pi / 180
            return Float(amplitude * level * sin(phase))
        }
        return AudioSamples(
            channels: Array(repeating: wave, count: channels), sampleRate: sampleRate)
    }

    private static func decibels(_ amplitude: Double) -> Double { 20 * log10(amplitude) }

    /// Its samples fall 45° either side of each crest, so they read 3 dB
    /// under the waveform's peak, which only the points between them show.
    @Test(arguments: [44_100.0, 48_000.0])
    func aToneAtAQuarterOfTheRateReadsItsPeakBetweenSamples(sampleRate: Double) throws {
        // Arrange
        let tone = Self.tone(
            sampleRate / 4, amplitude: 0.5, phaseDegrees: 45, sampleRate: sampleRate)

        // Act
        let peak = try #require(TruePeak(of: tone))

        // Assert: the samples' -9.03 dB would miss by 3 dB
        #expect(abs(peak.value - Self.decibels(0.5)) <= 0.25)
    }

    /// The standard's filter reads a tone within a third of a decibel of
    /// its peak across the band, wherever the samples fall in its cycle.
    @Test(arguments: [
        (997.0, 0.0), (4_000.0, 30.0), (8_000.0, 80.0), (11_025.0, 22.5), (12_000.0, 60.0),
        (16_000.0, 10.0),
    ])
    func aTonesTruePeakIsItsAmplitude(frequency: Double, phaseDegrees: Double) throws {
        // Arrange
        let tone = Self.tone(frequency, amplitude: 0.25, phaseDegrees: phaseDegrees)

        // Act
        let peak = try #require(TruePeak(of: tone))

        // Assert
        #expect(abs(peak.value - Self.decibels(0.25)) <= 0.33)
    }

    /// The filter's points fall between samples, and rebuild a lone sample
    /// lower than it is: the sample itself still counts.
    @Test func aTruePeakIsNeverUnderTheSamplePeak() throws {
        // Arrange: one sample at full scale, silence around it
        var samples = [Float](repeating: 0, count: 64)
        samples[32] = -1
        let click = AudioSamples(channels: [samples], sampleRate: 44_100)

        // Act
        let peak = try #require(TruePeak(of: click))

        // Assert
        #expect(peak.value >= 0)
    }

    @Test func theLoudestChannelSetsTheTruePeak() throws {
        // Arrange: left at -12 dB, right at -6 dB
        let left = Self.tone(997, amplitude: 0.25, channels: 1).channels[0]
        let right = Self.tone(997, amplitude: 0.5, channels: 1).channels[0]
        let stereo = AudioSamples(channels: [left, right], sampleRate: 44_100)

        // Act
        let peak = try #require(TruePeak(of: stereo))

        // Assert
        #expect(abs(peak.value - Self.decibels(0.5)) <= 0.05)
    }

    @Test(arguments: [0, 4_410])
    func silenceHasNoTruePeak(frames: Int) {
        // Arrange
        let silence = AudioSamples(
            channels: [[Float](repeating: 0, count: frames)], sampleRate: 44_100)

        // Act
        let peak = TruePeak(of: silence)

        // Assert
        #expect(peak == nil)
    }
}
