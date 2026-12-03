import Analysis
import Audio
import Testing

/// Reference cases from EBU Tech 3341 (loudness metering, "EBU Mode").
struct LoudnessTests {
    @Test(arguments: [48_000.0, 44_100.0])
    func aOneKilohertzSineAtMinus23DBFSMeasuresMinus23LUFS(sampleRate: Double) throws {
        // Arrange: EBU Tech 3341 test case 1
        let signal = Signals.sine(
            frequency: 1_000, levelDBFS: -23, seconds: 20, sampleRate: sampleRate)

        // Act
        let loudness = try #require(Loudness.integrated(of: signal))

        // Assert
        #expect(abs(loudness.value - -23) <= 0.1)
    }

    @Test func aSignalSixDecibelsQuieterMeasuresSixLUFSLower() throws {
        // Arrange: EBU Tech 3341 test case 2 (-33 dBFS)
        let signal = Signals.sine(frequency: 1_000, levelDBFS: -33, seconds: 20)

        // Act
        let loudness = try #require(Loudness.integrated(of: signal))

        // Assert
        #expect(abs(loudness.value - -33) <= 0.1)
    }

    @Test func quietPassagesBelowTheRelativeGateDoNotPullTheResultDown() throws {
        // Arrange: EBU Tech 3341 test case 4 (shortened): -36, -23, -36 dBFS
        let quiet = Signals.sine(frequency: 1_000, levelDBFS: -36, seconds: 10)
        let loud = Signals.sine(frequency: 1_000, levelDBFS: -23, seconds: 20)
        let signal = Signals.concatenate(Signals.concatenate(quiet, loud), quiet)

        // Act
        let loudness = try #require(Loudness.integrated(of: signal))

        // Assert
        #expect(abs(loudness.value - -23) <= 0.1)
    }

    @Test func silenceHasNoLoudness() {
        // Arrange
        let signal = Signals.silence(seconds: 5)

        // Act
        let loudness = Loudness.integrated(of: signal)

        // Assert
        #expect(loudness == nil)
    }

    @Test func aSignalShorterThanOneBlockHasNoLoudness() {
        // Arrange: a gating block is 400 ms
        let signal = Signals.sine(frequency: 1_000, levelDBFS: -23, seconds: 0.3)

        // Act
        let loudness = Loudness.integrated(of: signal)

        // Assert
        #expect(loudness == nil)
    }
}
