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

    @Test func reloadingSharesTheSoundOfTakesAlreadyLoaded() throws {
        // Arrange: two takes loaded, then a third recorded
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 0, speed: 1), in: song, sampleRate: 44_100)
        try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 9, speed: 1), in: song, sampleRate: 44_100)
        let before = TakeFiles.load(from: song, sampleRate: 44_100)
        let third = Take(samples: Self.tone, sourceStart: 99, speed: 1)
        try TakeFiles.save(third, in: song, sampleRate: 44_100)

        // Act
        let after = TakeFiles.load(
            from: song, sampleRate: 44_100,
            reusing: Dictionary(uniqueKeysWithValues: before.map { ($0.take.id, $0.take) }))

        // Assert: the first two are the very takes held; only the third is read
        #expect(after.count == 3)
        #expect(after[0].take === before[0].take)
        #expect(after[1].take === before[1].take)
        #expect(after[2].take.id == third.id)
    }

    @Test func takesSavedAtOnceAreAllKept() async throws {
        // Arrange: sixteen short takes
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let takes = (0..<16).map {
            Take(samples: Array(Self.tone.prefix(4_410)), sourceStart: $0 * 10, speed: 1)
        }

        // Act: all saved at once, off the main actor, as the player saves
        await withTaskGroup(of: Void.self) { group in
            for take in takes {
                group.addTask { try? TakeFiles.save(take, in: song, sampleRate: 44_100) }
            }
        }

        // Assert: none lost to another's write of the list
        #expect(Set(TakeFiles.list(in: song).map(\.id)) == Set(takes.map(\.id)))
    }

    @Test(arguments: [
        ("sourceStart", 9_223_372_036_854_775_000.0), ("sourceStart", -5.0),
        ("speed", 1e300), ("speed", 0.0),
    ])
    func aDamagedTakeIsLeftOutRatherThanPlayed(key: String, value: Double) throws {
        // Arrange: a take whose entry was hand-edited past anything playable
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 0, speed: 1), in: song, sampleRate: 44_100)
        let list = song.appending(path: "takes/takes.json")
        var entries = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: list)) as? [[String: Any]])
        entries[0][key] =
            key == "sourceStart" ? Int(exactly: value.rounded()) ?? Int.max - 9 : value
        try JSONSerialization.data(withJSONObject: entries).write(to: list)

        // Act
        let takes = TakeFiles.load(from: song, sampleRate: 44_100)

        // Assert: playing it would overflow, or it fits no speed the player plays
        #expect(takes.isEmpty)
    }
}
