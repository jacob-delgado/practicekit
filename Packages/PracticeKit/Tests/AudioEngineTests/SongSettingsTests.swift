import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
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

    @Test func theClickKeepsItsVolumeTimeSignatureAndAccent() throws {
        // Arrange: a song in 3/4 with the click at half volume, its accent
        // moved on two clicks
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let saved = SongSettings(
            mix: MixSettings(), speed: 1, keyShift: .none, correctsTuning: true,
            click: SongClickSetting(volume: 0.5), beatsPerBar: 3, accentOffset: 2)

        // Act
        try saved.save(to: song)
        let loaded = try SongSettings.load(from: song)

        // Assert
        #expect(loaded.click == SongClickSetting(volume: 0.5))
        #expect(loaded.beatsPerBar == 3)
        #expect(loaded.accentOffset == 2)
    }

    @Test func aFileFromBeforeMoveAccentAccentsTheFirstClick() throws {
        // Arrange: practice.json with the click set, but no accent moved
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let older = #"{"beatsPerBar":3,"clickVolume":0.5,"speed":0.75,"strips":{}}"#
        try Data(older.utf8).write(to: SongSettings.url(in: song))

        // Act
        let loaded = try SongSettings.load(from: song)

        // Assert: the click as it was, its accent on the first click
        #expect(loaded.beatsPerBar == 3)
        #expect(loaded.click == SongClickSetting(volume: 0.5))
        #expect(loaded.accentOffset == 0)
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
        #expect(loaded.click == SongClickSetting())
        #expect(loaded.beatsPerBar == 4)
    }

    @Test func aClickTurnedOffReopensAtTheLevelItWasSetTo() throws {
        // Arrange: the click set quieter, then turned off
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        var click = SongClickSetting(volume: 0.3)
        click.turnOff()
        let saved = SongSettings(
            mix: MixSettings(), speed: 1, keyShift: .none, correctsTuning: true, click: click)

        // Act
        try saved.save(to: song)
        var loaded = try SongSettings.load(from: song).click
        loaded.turnOn()

        // Assert
        #expect(loaded.volume == 0.3)
    }

    /// Down to a quarter: a beginner learning a fast passage note by note
    /// needs slower than half.
    @Test(arguments: [(0.0, 0.25), (9.0, 1.25), (-2.0, 0.25), (0.3, 0.3)])
    func aSavedSpeedReadsWithinTheSlidersRange(saved: Double, read: Double) throws {
        // Arrange: a hand-edited file
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try Data(#"{"speed": \#(saved)}"#.utf8).write(to: SongSettings.url(in: song))

        // Act
        let settings = try SongSettings.load(from: song)

        // Assert
        #expect(settings.speed == read)
        #expect(SongSettings.speedRange.contains(settings.speed))
    }

    /// A hand-edited level of 0 would read as on but silent.
    @Test(arguments: [(Float(0.5), Float?.some(0), Float(0.05)), (0.5, 7, 1), (0.01, nil, 0.05)])
    func aSavedClickLevelReadsWithinItsLevels(volume: Float, level: Float?, read: Float) throws {
        // Arrange: a hand-edited file
        let saved = level.map { #", "clickLevel": \#($0)"# } ?? ""
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try Data(#"{"clickVolume": \#(volume)\#(saved)}"#.utf8).write(
            to: SongSettings.url(in: song))

        // Act
        let settings = try SongSettings.load(from: song)

        // Assert: on, and heard
        #expect(settings.click.isOn)
        #expect(settings.click.volume == read)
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

    /// A list of songs (a setlist, a scale's song) reads the settings saved.
    @Test func aListReadsTheSettingsSaved() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let saved = SongSettings(
            mix: MixSettings(), speed: 0.75, keyShift: .down(2), correctsTuning: false)
        try saved.save(to: song)

        // Act
        let read = SongSettings.peek(in: song)

        // Assert
        #expect(read == saved)
    }

    /// A list shows what it can, and leaves a damaged file where it is,
    /// for the song's own screen to set aside and say.
    @Test func aListLeavesADamagedFileWhereItIs() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let file = song.appending(path: "practice.json")
        try Data("{not json".utf8).write(to: file)

        // Act
        let read = SongSettings.peek(in: song)

        // Assert
        #expect(read == nil)
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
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
            mix: mix, speed: 0.75, keyShift: .down(2), correctsTuning: false, beatsPerBar: 3)

        // Act
        let named = changed.changes(since: kept)
        changed = kept

        // Assert: lowercase mid-sentence, the last after "and"
        #expect(named == "mix, speed, key setting, Match Your Tuner setting and click")
        #expect(changed.changes(since: kept) == nil)
    }
}
