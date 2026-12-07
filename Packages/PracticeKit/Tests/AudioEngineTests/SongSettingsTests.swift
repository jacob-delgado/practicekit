import Audio
import AudioEngine
import Foundation
import Library
import Testing
import Theory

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
        let saved = SongSettings(mix: mix, speed: 0.75, keyShift: .down(2), correctsTuning: false)

        // Act
        try saved.save(to: song)
        let loaded = try SongSettings.load(from: song)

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
        let loaded = try SongSettings.load(from: song)

        // Assert
        #expect(loaded == SongSettings())
        #expect(loaded.speed == 1 && loaded.keyShift == .none && loaded.correctsTuning)
    }

    @Test func theClickKeepsItsVolumeAndTimeSignature() throws {
        // Arrange: a song in 3/4 with the click at half volume
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let saved = SongSettings(
            mix: MixSettings(), speed: 1, keyShift: .none, correctsTuning: true, clickVolume: 0.5,
            beatsPerBar: 3)

        // Act
        try saved.save(to: song)
        let loaded = try SongSettings.load(from: song)

        // Assert
        #expect(loaded.clickVolume == 0.5)
        #expect(loaded.beatsPerBar == 3)
    }

    @Test func aFileFromBeforeTheClickKeepsEverythingElse() throws {
        // Arrange: practice.json as an earlier version wrote it
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let older = #"{"correctsTuning":false,"keyShift":-2,"speed":0.75,"strips":{}}"#
        try Data(older.utf8).write(to: SongSettings.url(in: song))

        // Act
        let loaded = try SongSettings.load(from: song)

        // Assert: its speed and key are kept, not lost to the defaults
        #expect(loaded.speed == 0.75)
        #expect(loaded.keyShift == .down(2))
        #expect(!loaded.correctsTuning)
        #expect(loaded.clickVolume == 0)
        #expect(loaded.beatsPerBar == 4)
    }

    @Test(arguments: [(0.0, 0.5), (9.0, 1.25), (-2.0, 0.5)])
    func aSavedSpeedOutsideTheSlidersRangeReadsWithinIt(saved: Double, read: Double) throws {
        // Arrange: a hand-edited file
        let json = Data(#"{"speed": \#(saved)}"#.utf8)

        // Act
        let settings = try JSONDecoder().decode(SongSettings.self, from: json)

        // Assert
        #expect(settings.speed == read)
        #expect(SongSettings.speedRange.contains(settings.speed))
    }

    @Test func aDamagedFileIsSetAsideAndSaid() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try Data("{not json".utf8).write(to: song.appending(path: "practice.json"))

        // Act & Assert
        #expect(throws: SongFile.Failure.damaged(setAside: "practice.damaged.json")) {
            try SongSettings.load(from: song)
        }
    }
}
