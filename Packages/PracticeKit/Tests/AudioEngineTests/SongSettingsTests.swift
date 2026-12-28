import Audio
import AudioEngine
import Foundation
import PracticeVocabulary
import Testing
import Theory

struct SongSettingsTests {
    @Test func theStripsKeptPlayAgainOverTheMix() {
        // Arrange
        var mix = MixSettings()
        mix[.other].isMuted = true
        mix[.drums].volume = 0.5
        mix[.vocals].placement = .left
        let kept = SongSettings(mix: mix, speed: 0.75, keyShift: .down(2), correctsTuning: false)

        // Act
        let restored = kept.apply(to: MixSettings())

        // Assert
        #expect(
            restored[.other].isMuted && restored[.drums].volume == 0.5
                && restored[.vocals].placement == .left)
    }

    @Test func applyingKeepsTheStoredGain() {
        // Arrange
        var current = MixSettings()
        current.storedGain = Decibels(-1.5)

        // Act
        let applied = SongSettings().apply(to: current)

        // Assert
        #expect(applied.storedGain == Decibels(-1.5))
    }

    /// A save that fails names only what changed since the last one kept:
    /// Slower alone is "speed", never "mix, speed and key setting".
    @Test func aChangeNamesOnlyWhatChanged() {
        // Arrange
        let kept = SongSettings()
        var slower = kept
        slower.speed = 0.75

        // Act
        let changed = slower.changes(since: kept)

        // Assert
        #expect(changed == "speed")
    }

    @Test func everyChangeIsNamedInPlainWords() {
        // Arrange
        let kept = SongSettings()
        var mix = MixSettings()
        mix[.other].isMuted = true
        var changed = SongSettings(
            mix: mix, speed: 0.75, keyShift: .down(2), correctsTuning: false,
            click: SongClickSetting(volume: 0.5))

        // Act
        let named = changed.changes(since: kept)
        changed = kept

        // Assert: lowercase mid-sentence, the last after "and"
        #expect(named == "mix, speed, key setting, Match Your Tuner setting and click")
        #expect(changed.changes(since: kept) == nil)
    }

    /// A song never set up reads with no strips, and plays with all four
    /// as they start: Slower alone is still "speed".
    @Test func aFirstChangeOfASongNeverSetUpNamesOnlyIt() {
        // Arrange
        let neverSetUp = SongSettings()
        let slower = SongSettings(
            mix: MixSettings(), speed: 0.75, keyShift: .none, correctsTuning: true)

        // Act
        let changed = slower.changes(since: neverSetUp)

        // Assert
        #expect(changed == "speed")
    }
}
