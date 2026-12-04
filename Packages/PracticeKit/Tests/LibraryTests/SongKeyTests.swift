import Foundation
import Library
import Testing

struct SongKeyTests {
    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "SongKey-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aSongsKeyGuessIsKeptBesideIt() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act: A minor
        try SongKey(tonic: 9, isMinor: true).save(to: song)
        let loaded = SongKey.load(from: song)

        // Assert
        #expect(loaded == SongKey(tonic: 9, isMinor: true))
    }

    @Test func aMinorKeyIsOnTheCircleWithItsRelativeMajor() {
        // Act & Assert: A minor sits with C major; G major with itself
        #expect(SongKey(tonic: 9, isMinor: true).circleTonic == 0)
        #expect(SongKey(tonic: 7, isMinor: false).circleTonic == 7)
    }

    @Test func aSongNeverAnalyzedHasNoKey() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act & Assert
        #expect(SongKey.load(from: song) == nil)
    }
}
