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

    /// `frames` of silence but for a pulse peaking at `center`: a sinc at
    /// half scale, Hann-windowed over 13 frames either side, each sample
    /// held to a 1,024th so it is exact.
    private static func pulse(peakingAt center: Double, frames: Int) -> [Float] {
        var samples = [Float](repeating: 0, count: frames)
        let before = Int(center.rounded(.down))
        for frame in (before - 13)...(before + 13) {
            let distance = Double(frame) - center
            let sinc = sin(.pi * distance) / (.pi * distance)
            let window = 0.5 + 0.5 * cos(.pi * distance / 14)
            samples[frame] = Float((1_024 * 0.5 * sinc * window).rounded(.toNearestOrEven) / 1_024)
        }
        return samples
    }

    /// EBU Tech 3341's true-peak signals, cases 15 to 19: a sine at a
    /// quarter, a sixth or an eighth of the rate, its samples falling where
    /// each case puts them in its cycle, and its peak. Each case's peak is
    /// read within the +0.2/-0.4 dB the EBU allows a meter, at both rates.
    @Test(arguments: EBUCase.truePeak, [44_100.0, 48_000.0])
    func eachOfEBUsTruePeakCasesReadsWithinItsTolerance(
        ebuCase: EBUCase, sampleRate: Double
    ) throws {
        // Arrange
        let tone = Self.tone(
            sampleRate / ebuCase.rateOver, amplitude: ebuCase.amplitude,
            phaseDegrees: ebuCase.phaseDegrees, sampleRate: sampleRate)

        // Act
        let peak = try #require(TruePeak(of: tone))

        // Assert
        let error = peak.value - Self.decibels(ebuCase.amplitude)
        #expect((-0.4...0.2).contains(error), "case \(ebuCase.number): \(error) dB")
    }

    /// A pulse whose waveform peaks an eighth, three eighths, five eighths
    /// or seven eighths of a sample after a frame, where each of the
    /// filter's four phases rebuilds a point, read as a direct convolution
    /// in double precision with the standard's 48 taps reads it: every tap
    /// of the phase it peaks on weighs in, so a digit mistyped in any of
    /// them moves the reading past the tolerance.
    @Test(arguments: [
        (0.125, -6.132_217_794_794_583), (0.375, -6.617_208_294_947_282),
        (0.625, -6.617_208_294_947_282), (0.875, -6.132_217_794_794_583),
    ])
    func aPulseBetweenSamplesReadsAsTheStandardsFilterRebuildsIt(
        offset: Double, rebuilt: Double
    ) throws {
        // Arrange
        let pulse = AudioSamples(
            channels: [Self.pulse(peakingAt: 40 + offset, frames: 80)], sampleRate: 48_000)

        // Act
        let peak = try #require(TruePeak(of: pulse))

        // Assert
        #expect(abs(peak.value - rebuilt) <= 0.000_5)
    }

    /// The meter works through a recording 65,536 frames at a time: a
    /// pulse reads the same near its start as across the place where one
    /// piece ends and the next begins.
    @Test(arguments: [40, 65_530, 65_536, 65_541])
    func aPulseReadsTheSameWhereverItFallsInALongRecording(frame: Int) throws {
        // Arrange: three seconds, silent but for the pulse
        let pulse = AudioSamples(
            channels: [Self.pulse(peakingAt: Double(frame) + 0.125, frames: 144_000)],
            sampleRate: 48_000)

        // Act
        let peak = try #require(TruePeak(of: pulse))

        // Assert
        #expect(abs(peak.value + 6.132_217_794_794_583) <= 0.000_5)
    }

    /// A lone sample shows in the peaks of the frames that help rebuild a
    /// point it helps rebuild: the 11 either side of it and its own, and
    /// no more, near the recording's start and across the place where
    /// one piece of the meter's work ends and the next begins.
    @Test(arguments: [40, 65_530, 65_536, 65_541])
    func aSamplesFramePeaksSpanTheFramesItsPointsAreRebuiltFrom(frame: Int) throws {
        // Arrange: three seconds, silent but for the sample
        var samples = [Float](repeating: 0, count: 144_000)
        samples[frame] = 0.5
        let audio = AudioSamples(channels: [samples], sampleRate: 48_000)

        // Act
        let peaks = TruePeak.framePeaks(of: audio)

        // Assert
        let reached =
            try #require(peaks.firstIndex { $0 > 0 })...#require(peaks.lastIndex { $0 > 0 })
        #expect(reached == (frame - 11)...(frame + 11))
    }

    /// The standard's filter reads a tone close to its peak across the
    /// band, wherever the samples fall in its cycle: up to 0.23 dB high,
    /// the ripple of its two middle phases near 3.75 and 11.25 kHz, and
    /// within the 0.4 dB under the EBU allows.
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
        #expect((-0.4...0.23).contains(peak.value - Self.decibels(0.25)))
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

/// One of EBU Tech 3341's true-peak signals: a sine at the rate over
/// `rateOver`, of `amplitude`, starting `phaseDegrees` into its cycle.
struct EBUCase: Sendable, CustomTestStringConvertible {
    let number: Int
    let rateOver: Double
    let amplitude: Double
    let phaseDegrees: Double

    var testDescription: String { "EBU Tech 3341 case \(number)" }

    /// Table 1's cases 15 to 19.
    static let truePeak = [
        EBUCase(number: 15, rateOver: 4, amplitude: 0.5, phaseDegrees: 0),
        EBUCase(number: 16, rateOver: 4, amplitude: 0.5, phaseDegrees: 45),
        EBUCase(number: 17, rateOver: 6, amplitude: 0.5, phaseDegrees: 60),
        EBUCase(number: 18, rateOver: 8, amplitude: 0.5, phaseDegrees: 67.5),
        EBUCase(number: 19, rateOver: 4, amplitude: 1.41, phaseDegrees: 45),
    ]
}
