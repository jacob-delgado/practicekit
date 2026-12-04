import AudioEngine
import Foundation
import Testing

struct TakeFilesTests {
    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "TakeFiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static let tone = (0..<44_100).map { Float(0.5 * sin(Double($0) / 10)) }

    @Test func aSavedTakeComesBackWhereItWasWithItsSound() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 12_345, speed: 0.75)

        // Act
        try TakeFiles.save(take, in: song, sampleRate: 44_100)
        let loaded = try #require(TakeFiles.load(from: song, sampleRate: 44_100).first)

        // Assert: placed as it was; the sound within 24-bit rounding
        #expect(loaded.take.id == take.id)
        #expect(loaded.take.sourceStart == 12_345)
        #expect(loaded.take.speed == 0.75)
        #expect(loaded.isHeard)
        #expect(loaded.take.samples.count == take.samples.count)
        #expect(zip(loaded.take.samples, take.samples).allSatisfy { abs($0 - $1) < 0.0001 })
    }

    @Test func takesCanBeMutedAndDeleted() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let first = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        let second = Take(samples: Self.tone, sourceStart: 50_000, speed: 1)
        try TakeFiles.save(first, in: song, sampleRate: 44_100)
        try TakeFiles.save(second, in: song, sampleRate: 44_100)

        // Act
        try TakeFiles.setHeard(false, for: first.id, in: song)
        try TakeFiles.delete(second.id, in: song)

        // Assert: oldest first; the deleted take's file is gone too
        let takes = TakeFiles.load(from: song, sampleRate: 44_100)
        #expect(takes.map(\.take.id) == [first.id])
        #expect(takes.first?.isHeard == false)
        let files = try FileManager.default.contentsOfDirectory(
            atPath: song.appending(path: "takes").path(percentEncoded: false))
        #expect(files.filter { $0.hasSuffix(".flac") }.count == 1)
    }

    @Test func aSongWithNoTakesHasNone() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act & Assert
        #expect(TakeFiles.load(from: song, sampleRate: 44_100).isEmpty)
    }

    @Test func takesAreListedWithoutReadingTheirSound() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 0.5)
        try TakeFiles.save(take, in: song, sampleRate: 44_100)

        // Act
        let listed = try #require(TakeFiles.list(in: song).first)

        // Assert: its identity, speed, and a file that exists
        #expect(listed.id == take.id)
        #expect(listed.speed == 0.5)
        #expect(FileManager.default.fileExists(atPath: listed.file.path(percentEncoded: false)))
    }
}
