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

    /// The harmonics' level against the fundamental, together, over
    /// `cycles` cycles of a tone `period` frames long from `start`: its
    /// total harmonic distortion, as a ratio.
    private static func harmonicDistortion(
        of wave: [Float], from start: Int, period: Int, cycles: Int
    ) -> Double {
        let count = period * cycles
        func magnitude(of harmonic: Int) -> Double {
            var real = 0.0
            var imaginary = 0.0
            for index in 0..<count {
                let angle = 2 * .pi * Double(harmonic * index) / Double(period)
                real += Double(wave[start + index]) * cos(angle)
                imaginary += Double(wave[start + index]) * sin(angle)
            }
            return (real * real + imaginary * imaginary).squareRoot()
        }
        let harmonics = (2...15).map { magnitude(of: $0) }
        return harmonics.map { $0 * $0 }.reduce(0, +).squareRoot() / magnitude(of: 1)
    }

    /// The level of the steady channel ``burstBesideASteadyLevel(decibelsOver:)``
    /// gives, from which ``cut(in:)`` reads the gain.
    private static let steady: Float = 0.1

    /// The frames the gain takes to come down: 5 ms.
    private static let attackFrames = Int((rate * 0.005).rounded())

    /// Left, 50 ms of a 1 kHz tone `decibelsOver` the ceiling half a
    /// second in; right, a steady quiet level, so the gain the channels
    /// share can be read from it.
    private static func burstBesideASteadyLevel(decibelsOver: Double) -> AudioSamples {
        let start = Int(rate / 2)
        let end = start + Int(rate * 0.05)
        let amplitude = pow(10, (ceiling.value + decibelsOver) / 20)
        let burst = (0..<Int(rate)).map { index -> Float in
            guard (start..<end).contains(index) else { return 0 }
            return Float(amplitude * cos(2 * .pi * 1_000 * Double(index - start) / rate))
        }
        let level = [Float](repeating: steady, count: burst.count)
        return AudioSamples(channels: [burst, level], sampleRate: rate)
    }

    /// The cut, in decibels, at each frame of the steady channel.
    private static func cut(in limited: AudioSamples) -> [Double] {
        limited.channels[1].map { -20 * log10(Double($0 / steady)) }
    }

    /// The first through the last frame of `audio` over the ceiling.
    private static func framesOver(in audio: AudioSamples) throws -> ClosedRange<Int> {
        let limit = Float(pow(10, ceiling.value / 20))
        let peaks = TruePeak.framePeaks(of: audio)
        let first = try #require(peaks.firstIndex { $0 > limit })
        let last = try #require(peaks.lastIndex { $0 > limit })
        return first...last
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
        // Arrange: three seconds of a quiet tone, and 50 ms half a second
        // in about 7 dB over the ceiling
        let quiet = Self.tone(220, amplitude: 0.1, seconds: 3)
        let burst = Self.toneBetweenSamples(amplitude: 2, seconds: 0.05)
        let start = Int(Self.rate / 2)
        var wave = quiet
        for (offset, sample) in burst.enumerated() { wave[start + offset] += sample }
        let audio = AudioSamples(channels: [wave], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(audio, ceiling: Self.ceiling)

        // Assert: the moment is at the ceiling; the audio before the
        // gain comes down (5 ms, and the filter's 12 frames) and after a
        // 7 dB cut has decayed to nothing a float can hold (under 2 s) as
        // it was
        let peak = try #require(TruePeak(of: limited))
        #expect(peak <= Self.ceiling)
        #expect(peak.value > -1.05)
        let before = start - Int(Self.rate * 0.006)
        let after = start + burst.count + Int(Self.rate * 2)
        #expect(limited.channels[0][..<before] == wave[..<before])
        #expect(limited.channels[0][after...] == wave[after...])
    }

    /// A mix that opens on a moment over the ceiling is turned down in
    /// time for its first frame, as if it had been looked ahead into from
    /// before the start, and the rest plays as it was once the cut has
    /// decayed: the whole mix isn't lowered for it.
    @Test func aLoudFirstMomentIsMetInTime() throws {
        // Arrange: three seconds of a quiet tone, and from its first frame
        // 10 ms of a 1 kHz tone about 7 dB over the ceiling
        var wave = Self.tone(220, amplitude: 0.1, seconds: 3)
        for index in 0..<Int(Self.rate / 100) {
            wave[index] += Float(2 * cos(2 * .pi * 1_000 * Double(index) / Self.rate))
        }
        let audio = AudioSamples(channels: [wave], sampleRate: Self.rate)
        try #require(Self.framesOver(in: audio).lowerBound == 0)

        // Act
        let limited = Limiter.limit(audio, ceiling: Self.ceiling)

        // Assert: the moment is at the ceiling; the quiet tone, once a
        // 7 dB cut has decayed to nothing a float can hold (under 2 s),
        // as it was
        let peak = try #require(TruePeak(of: limited))
        #expect(peak <= Self.ceiling)
        #expect(peak.value > -1.05)
        let after = Int(Self.rate / 100) + Int(Self.rate * 2)
        #expect(limited.channels[0][after...] == wave[after...])
    }

    /// A bass note held over the ceiling is turned down, not reshaped: a
    /// gain that swung within each cycle would add harmonics, heard as
    /// distortion.
    @Test func aBassNoteOverTheCeilingKeepsItsShape() {
        // Arrange: G1, 49 Hz, 900 frames a cycle, 3 dB over the ceiling
        let note = Self.tone(49, amplitude: Float(pow(10, 2.0 / 20)), seconds: 1)
        let audio = AudioSamples(channels: [note], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(audio, ceiling: Self.ceiling)

        // Assert: its harmonics together under -40 dB, four cycles from
        // 0.3 s in
        let distortion = Self.harmonicDistortion(
            of: limited.channels[0], from: 13_500, period: 900, cycles: 4)
        #expect(distortion < 0.01)
    }

    /// Audio already under the ceiling plays as it was, however close
    /// under it, even with a loud moment later on.
    @Test func audioJustUnderTheCeilingIsLeftAsItWas() throws {
        // Arrange: a second of tone within 0.03 dB under the ceiling, then
        // a loud moment
        let underneath = Self.tone(100, amplitude: Float(pow(10, -1.025 / 20)), seconds: 1)
        let close = try #require(
            TruePeak(of: AudioSamples(channels: [underneath], sampleRate: Self.rate)))
        try #require(close <= Self.ceiling && close.value > -1.03)
        let wave = underneath + Self.toneBetweenSamples(amplitude: 2, seconds: 0.05)

        // Act
        let limited = Limiter.limit(
            AudioSamples(channels: [wave], sampleRate: Self.rate), ceiling: Self.ceiling)

        // Assert: the second, up to where the gain comes down for the
        // loud moment (5 ms, and the filter's 12 frames), as it was
        let untouched = underneath.count - Int(Self.rate * 0.006)
        #expect(limited.channels[0][..<untouched] == wave[..<untouched])
    }

    /// The gain comes down over the same 5 ms before a loud moment, and
    /// recovers at the same pace after it, however far over it is: from
    /// the last peak the cut, in decibels, decays a little slower for
    /// 5 ms while the look-ahead lets go of it, then falls by the same
    /// share every moment, to 1/e of itself in 100 ms.
    @Test(arguments: [1.0, 6.0])
    func theGainTakesTheSameTimeAtAnyDepth(decibelsOver: Double) throws {
        // Arrange
        let audio = Self.burstBesideASteadyLevel(decibelsOver: decibelsOver)
        let over = try Self.framesOver(in: audio)

        // Act
        let limited = Limiter.limit(audio, ceiling: Self.ceiling)

        // Assert: down over the 5 ms before the first frame over; from
        // 5 ms after the last, once the look-ahead has let go of it, a
        // time constant of 100 ms
        let cut = Self.cut(in: limited)
        let firstLowered = try #require(cut.firstIndex { $0 > 0 })
        #expect(over.lowerBound - firstLowered == Self.attackFrames - 1)
        let letGo = over.upperBound + Self.attackFrames
        let timeConstant = Int(Self.rate * 0.1)
        #expect(abs(cut[letGo + timeConstant] / cut[letGo] - exp(-1)) < 0.001)
    }

    /// The gain comes down in a straight line in decibels across the
    /// whole 5 ms, not all at once: a step in the gain would click on
    /// whatever plays under the loud moment.
    @Test(arguments: [1.0, 6.0], [0.25, 0.5, 0.75])
    func theGainComesDownInAStraightLine(decibelsOver: Double, share: Double) throws {
        // Arrange
        let audio = Self.burstBesideASteadyLevel(decibelsOver: decibelsOver)
        let firstOver = try Self.framesOver(in: audio).lowerBound

        // Act
        let limited = Limiter.limit(audio, ceiling: Self.ceiling)

        // Assert: `share` of the cut `share` of the way down
        let cut = Self.cut(in: limited)
        let frame = firstOver - Int((Double(Self.attackFrames - 1) * (1 - share)).rounded())
        #expect(abs(cut[frame] / cut[firstOver] - share) < 0.02)
    }

    /// What the shaped gain leaves over the ceiling, which music never
    /// has, is lowered evenly: every sample by the same gain, to just
    /// under the ceiling.
    @Test func audioOverTheCeilingIsLoweredEvenlyUnderIt() throws {
        // Arrange: two tones, about 4 dB over the ceiling
        let wave = zip(Self.tone(110, amplitude: 1), Self.tone(165, amplitude: 0.5)).map { $0 + $1 }
        let loud = AudioSamples(channels: [wave], sampleRate: Self.rate)

        // Act
        let lowered = Limiter.evenlyLowered(loud, under: Self.ceiling)

        // Assert: at the ceiling, every sample by one gain
        let peak = try #require(TruePeak(of: lowered))
        #expect(peak <= Self.ceiling)
        #expect(peak.value > -1.05)
        let gains = zip(lowered.channels[0], wave).filter { abs($0.1) > 0.01 }.map { $0 / $1 }
        let spread = try #require(gains.max()) - #require(gains.min())
        #expect(spread < 0.000_001)
    }

    @Test func audioUnderTheCeilingIsNotLoweredEvenly() {
        // Arrange
        let quiet = AudioSamples(channels: [Self.tone(100, amplitude: 0.5)], sampleRate: Self.rate)

        // Act
        let lowered = Limiter.evenlyLowered(quiet, under: Self.ceiling)

        // Assert
        #expect(lowered.channels == quiet.channels)
    }

    /// Channels that are mixes of their own are limited each on its own:
    /// a loud one beside a quiet one leaves the quiet one as it was.
    @Test func eachChannelIsLimitedOnItsOwn() throws {
        // Arrange
        let quiet = Self.tone(150, amplitude: 0.5)
        let audio = AudioSamples(
            channels: [Self.tone(100, amplitude: 2), quiet], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limitEachChannel(audio, ceiling: Self.ceiling)

        // Assert: the loud one at the ceiling, the quiet one as it was
        let loudPeak = try #require(
            TruePeak(of: AudioSamples(channels: [limited.channels[0]], sampleRate: Self.rate)))
        #expect(loudPeak <= Self.ceiling)
        #expect(loudPeak.value > -1.05)
        #expect(limited.channels[1] == quiet)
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
