import AudioEngine
import Observation
import PracticeVocabulary
import Synchronization
import Testing

@MainActor
struct MixerStripsTests {
    /// A mix with `stem`'s fader at `volume`, the rest as they start.
    private static func mix(_ stem: Stem, at volume: Float) -> MixSettings {
        var mix = MixSettings()
        mix[stem].volume = volume
        return mix
    }

    @Test func eachStripShowsItsStemAsMixed() {
        // Arrange
        let strips = MixerStrips()
        var mix = MixSettings()
        mix[.bass].isMuted = true
        mix[.vocals].placement = .left

        // Act
        strips.show(mix)

        // Assert
        for stem in Stem.allCases {
            #expect(strips[stem] == mix[stem])
        }
    }

    /// A fader dragged changes the mix many times a second: a view
    /// showing another stem's strip is drawn again for none of them.
    @Test(arguments: Stem.allCases)
    func aChangeToAnotherStemLeavesAStripAlone(_ stem: Stem) throws {
        // Arrange
        let strips = MixerStrips()
        let other = try #require(Stem.allCases.first { $0 != stem })
        strips.show(Self.mix(other, at: 0.5))
        let told = Self.tracking(stem, of: strips)

        // Act
        strips.show(Self.mix(other, at: 0.6))

        // Assert
        #expect(!told.wasTold)
        #expect(strips[other].volume == 0.6)
    }

    @Test(arguments: Stem.allCases)
    func aChangeToItsStemTellsItsStrip(_ stem: Stem) {
        // Arrange
        let strips = MixerStrips()
        strips.show(Self.mix(stem, at: 0.5))
        let told = Self.tracking(stem, of: strips)

        // Act
        strips.show(Self.mix(stem, at: 0.6))

        // Assert
        #expect(told.wasTold)
    }

    /// Whether `strips` has told a view showing `stem`'s strip that it
    /// changed, from now on.
    private static func tracking(_ stem: Stem, of strips: MixerStrips) -> StripTold {
        let told = StripTold()
        withObservationTracking {
            _ = strips[stem]
        } onChange: {
            told.tell()
        }
        return told
    }
}

/// Whether a strip's view was told what it shows changed.
private final class StripTold: Sendable {
    private let told = Mutex(false)

    var wasTold: Bool { told.withLock { $0 } }

    func tell() { told.withLock { $0 = true } }
}
