import AudioEngine
import Library
import Testing

/// Which stems a mix leaves out, and a mix with all but one heard again.
struct MixSettingsTests {
    /// A mix changed by `change`.
    private static func mix(_ change: (inout MixSettings) -> Void) -> MixSettings {
        var mix = MixSettings()
        change(&mix)
        return mix
    }

    @Test func aMutedGuitarIsLeftOutAlone() {
        // Arrange
        let mix = Self.mix { $0[.other].isMuted = true }

        // Act & Assert
        #expect(mix.leavesOut(only: .other))
    }

    @Test func everyStemButTheGuitarSoloedLeavesOutTheGuitarAlone() {
        // Arrange
        let mix = Self.mix { mix in
            for stem in [Stem.drums, .bass, .vocals] { mix[stem].isSoloed = true }
        }

        // Act & Assert
        #expect(mix.leavesOut(only: .other))
    }

    @Test func aMixWithEveryStemHeardLeavesNoneOut() {
        // Arrange
        let mix = MixSettings()

        // Act & Assert
        #expect(!mix.leavesOut(only: .other))
    }

    @Test(arguments: [
        ("the drums soloed", mix { $0[.drums].isSoloed = true }),
        (
            "the bass muted too",
            mix {
                $0[.other].isMuted = true; $0[.bass].isMuted = true
            }
        ),
        (
            "the vocals faded out too",
            mix {
                $0[.other].isMuted = true; $0[.vocals].volume = 0
            }
        ),
    ])
    func aMixMissingMoreThanTheGuitarDoesntLeaveOutTheGuitarAlone(
        _ how: String, _ mix: MixSettings
    ) {
        // Act & Assert
        #expect(!mix.leavesOut(only: .other), "\(how)")
    }

    @Test func hearingEveryStemButTheGuitarBringsTheBandBackAndKeepsTheGuitarsStrip() {
        // Arrange: the drums soloed, the bass muted, the vocals faded out,
        // the guitar muted and down a little
        let mix = Self.mix { mix in
            mix[.drums].isSoloed = true
            mix[.bass].isMuted = true
            mix[.vocals].volume = 0
            mix[.other].isMuted = true
            mix[.other].volume = 0.5
        }

        // Act
        let heard = mix.hearingEvery(but: .other)

        // Assert: drums, bass and vocals all heard; the guitar's strip kept
        for stem in [Stem.drums, .bass, .vocals] {
            #expect(heard.effectiveGain(of: stem) > 0, "\(stem) heard")
        }
        #expect(heard[.other].isMuted)
        #expect(heard[.other].volume == 0.5)
        #expect(heard.leavesOut(only: .other))
    }
}
