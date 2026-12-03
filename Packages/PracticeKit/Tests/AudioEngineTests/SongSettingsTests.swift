import Audio
import AudioEngine
import Foundation
import Library
import Testing

struct SongSettingsTests {
    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "SongSettingsTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aSongReopensWithItsMixSpeedAndKey() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        var mix = MixSettings()
        mix[.other].isMuted = true
        mix[.drums].volume = 0.5
        mix[.vocals].placement = .left
        let saved = SongSettings(mix: mix, speed: 0.75, keyShift: -2, correctsTuning: false)

        // Act
        try saved.save(to: song)
        let loaded = SongSettings.load(from: song)

        // Assert
        #expect(loaded == saved)
        let restored = loaded.apply(to: MixSettings())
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

    @Test func aSongNeverSetUpOpensAsRecorded() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act
        let loaded = SongSettings.load(from: song)

        // Assert
        #expect(loaded == SongSettings())
        #expect(loaded.speed == 1 && loaded.keyShift == 0 && loaded.correctsTuning)
    }
}
