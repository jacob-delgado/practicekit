import Audio
import AudioEngine
import Library
import PracticeVocabulary
import Testing

struct StemMixerTests {
    /// Four stereo stems of two frames; each stem is a distinct constant so a
    /// mix shows which stems reached it, and at what gain.
    private let stems: [Stem: [[Float]]] = [
        .drums: [[1, 1], [1, 1]],
        .bass: [[2, 2], [2, 2]],
        .other: [[4, 4], [4, 4]],
        .vocals: [[8, 8], [8, 8]],
    ]

    private func mix(_ settings: MixSettings) -> [[Float]] {
        StemMixer.mix(stems, settings: settings, frames: 2)
    }

    @Test func atDefaultSettingsEveryStemIsSummed() {
        // Arrange
        let settings = MixSettings()

        // Act
        let output = mix(settings)

        // Assert
        #expect(output == [[15, 15], [15, 15]])
    }

    @Test func aMutedStemIsLeftOut() {
        // Arrange
        var settings = MixSettings()
        settings[.other].isMuted = true

        // Act
        let output = mix(settings)

        // Assert: no guitar
        #expect(output == [[11, 11], [11, 11]])
    }

    @Test func soloingPlaysOnlyTheSoloedStemsEvenIfOneIsMuted() {
        // Arrange
        var settings = MixSettings()
        settings[.bass].isSoloed = true
        settings[.drums].isSoloed = true
        settings[.drums].isMuted = true

        // Act
        let output = mix(settings)

        // Assert
        #expect(output == [[3, 3], [3, 3]])
    }

    @Test func volumeScalesAStem() {
        // Arrange
        var settings = MixSettings()
        settings[.vocals].volume = 0.5
        settings[.other].volume = 0

        // Act
        let output = mix(settings)

        // Assert
        #expect(output == [[7, 7], [7, 7]])
    }

    @Test func aStemPlacedLeftIsFoldedToMonoInTheLeftChannelOnly() {
        // Arrange: the "guitar left, band right" split
        var settings = MixSettings()
        settings[.other].placement = .left
        settings[.drums].placement = .right
        settings[.bass].isMuted = true
        settings[.vocals].isMuted = true

        // Act
        let output = mix(settings)

        // Assert: equal-power fold, (L + R) / sqrt(2)
        let folded4 = Float(8 / 2.0.squareRoot())
        let folded1 = Float(2 / 2.0.squareRoot())
        #expect(output[0].allSatisfy { abs($0 - folded4) < 1e-5 })
        #expect(output[1].allSatisfy { abs($0 - folded1) < 1e-5 })
    }

    @Test func theStoredGainOfFlacStemsIsUndone() {
        // Arrange: stems stored 6.02 dB down are restored to their level
        var settings = MixSettings()
        settings.storedGain = Decibels(-6.0206)
        for stem in [Stem.bass, .other, .vocals] { settings[stem].isMuted = true }

        // Act
        let output = mix(settings)

        // Assert
        #expect(output[0].allSatisfy { abs($0 - 2) < 1e-3 })
    }
}
