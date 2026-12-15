import AudioEngine
import Foundation
import Library
import Testing

struct TakeFilesTests {
    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "TakeFiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static let tone = (0..<44_100).map { Float(0.5 * sin(Double($0) / 10)) }
    private static let sam = UUID()
    private static let alex = UUID()

    /// Where Sam's `take` of `song` keeps its sound.
    private static func sound(of take: Take, in song: URL) -> URL {
        TakeFiles.folder(recordedBy: sam, in: song).appending(path: "\(take.id.uuidString).flac")
    }

    @Test func aSavedTakeComesBackWhereItWasWithItsSound() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 12_345, speed: 0.75)

        // Act
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        let loaded = try #require(
            TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100).kept.first)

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
        _ = try TakeFiles.save(first, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        _ = try TakeFiles.save(second, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act
        try TakeFiles.setHeard(false, for: first.id, recordedBy: Self.sam, in: song)
        try TakeFiles.delete(second.id, recordedBy: Self.sam, in: song)

        // Assert: oldest first; the deleted take's file is gone too
        let takes = try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100).kept
        #expect(takes.map(\.take.id) == [first.id])
        #expect(takes.first?.isHeard == false)
        let files = try FileManager.default.contentsOfDirectory(
            atPath: TakeFiles.folder(recordedBy: Self.sam, in: song).path(percentEncoded: false))
        #expect(files.filter { $0.hasSuffix(".flac") }.count == 1)
    }

    @Test func aSongWithNoTakesHasNone() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }

        // Act & Assert
        #expect(
            try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100).kept.isEmpty)
    }

    @Test func takesAreListedWithoutReadingTheirSound() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 0.5)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act
        let listed = try #require(TakeFiles.list(recordedBy: Self.sam, in: song).first)

        // Assert: its identity, speed, and a file that exists
        #expect(listed.id == take.id)
        #expect(listed.speed == 0.5)
        #expect(FileManager.default.fileExists(atPath: listed.file.path(percentEncoded: false)))
    }

    @Test func reloadingSharesTheSoundOfTakesAlreadyLoaded() throws {
        // Arrange: two takes loaded, then a third recorded
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        _ = try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 0, speed: 1), recordedBy: Self.sam, in: song,
            sampleRate: 44_100)
        _ = try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 9, speed: 1), recordedBy: Self.sam, in: song,
            sampleRate: 44_100)
        let before = try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100).kept
        let third = Take(samples: Self.tone, sourceStart: 99, speed: 1)
        _ = try TakeFiles.save(third, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act
        let after = try TakeFiles.load(
            recordedBy: Self.sam, from: song, sampleRate: 44_100,
            reusing: Dictionary(uniqueKeysWithValues: before.map { ($0.take.id, $0.take) })
        ).kept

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
                group.addTask {
                    _ = try? TakeFiles.save(
                        take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
                }
            }
        }

        // Assert: none lost to another's write of the list
        #expect(
            Set(TakeFiles.list(recordedBy: Self.sam, in: song).map(\.id)) == Set(takes.map(\.id)))
    }

    @Test(arguments: [
        ("sourceStart", 9_223_372_036_854_775_000.0), ("sourceStart", -5.0),
        ("speed", 1e300), ("speed", 0.0),
    ])
    func aDamagedTakeIsLeftOutRatherThanPlayed(key: String, value: Double) throws {
        // Arrange: a take whose entry was hand-edited past anything playable
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        _ = try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 0, speed: 1), recordedBy: Self.sam, in: song,
            sampleRate: 44_100)
        let list = TakeFiles.listFile(recordedBy: Self.sam, in: song)
        var entries = try #require(
            JSONSerialization.jsonObject(with: Data(contentsOf: list)) as? [[String: Any]])
        entries[0][key] =
            key == "sourceStart" ? Int(exactly: value.rounded()) ?? Int.max - 9 : value
        try JSONSerialization.data(withJSONObject: entries).write(to: list)

        // Act
        let takes = try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100).kept

        // Assert: playing it would overflow, or it fits no speed the player plays
        #expect(takes.isEmpty)
    }

    @Test func aDamagedListOfTakesIsSetAsideAndSaid() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let takes = TakeFiles.folder(recordedBy: Self.sam, in: song)
        try FileManager.default.createDirectory(at: takes, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: takes.appending(path: "takes.json"))

        // Act & Assert
        #expect(throws: SongFile.Failure.damaged(setAside: "takes.damaged.json")) {
            try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100)
        }
    }

    @Test func aTakeSavedOverADamagedListStartsANewOne() throws {
        // Arrange: the list was damaged after the song's takes were read
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let takes = TakeFiles.folder(recordedBy: Self.sam, in: song)
        try FileManager.default.createDirectory(at: takes, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: takes.appending(path: "takes.json"))
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)

        // Act
        let setAside = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Assert: the take is kept, and the damaged list is named
        #expect(setAside == "takes.damaged.json")
        #expect(
            try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100).kept.map(
                \.take.id) == [take.id])
    }

    @Test func aTakeWhoseSoundCantBeReadIsListedToDelete() throws {
        // Arrange: a take whose sound file was damaged
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try Data("not a sound".utf8).write(to: Self.sound(of: take, in: song))

        // Act
        let loaded = try TakeFiles.load(recordedBy: Self.sam, from: song, sampleRate: 44_100)

        // Assert
        #expect(loaded.kept.isEmpty)
        #expect(loaded.unreadable.map(\.id) == [take.id])
    }

    @Test func aTakeWhoseSoundCantBeDeletedStaysListed() throws {
        // Arrange: the takes folder can't be changed
        let song = try Self.folder()
        let takes = TakeFiles.folder(recordedBy: Self.sam, in: song).path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: takes)
            try? FileManager.default.removeItem(at: song)
        }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: takes)

        // Act
        #expect(throws: (any Error).self) {
            try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)
        }

        // Assert: neither its sound nor its place in the list is lost
        #expect(TakeFiles.list(recordedBy: Self.sam, in: song).map(\.id) == [take.id])
    }

    @Test func aTakeWhoseSoundIsGoneCanStillBeDeleted() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.removeItem(at: Self.sound(of: take, in: song))

        // Act
        try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)

        // Assert
        #expect(TakeFiles.list(recordedBy: Self.sam, in: song).isEmpty)
    }

    @Test func aTakeSavedAfterItsSongWasMovedToTheTrashFailsAndMakesNoFolder() throws {
        // Arrange: the song's folder is gone, as a song moved to the Trash
        let song = try Self.folder()
        try FileManager.default.removeItem(at: song)
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)

        // Act
        #expect(throws: TakeFiles.SaveFailure.songFolderGone) {
            try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        }

        // Assert: no folder made again where the song was
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    @Test func onePersonsTakeIsNotListedForAnother() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let samsTake = Take(samples: Self.tone, sourceStart: 0, speed: 1)

        // Act
        _ = try TakeFiles.save(samsTake, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Assert: Sam's alone, neither listed nor played for Alex
        #expect(TakeFiles.list(recordedBy: Self.alex, in: song).isEmpty)
        #expect(
            try TakeFiles.load(recordedBy: Self.alex, from: song, sampleRate: 44_100).kept.isEmpty)
        #expect(TakeFiles.list(recordedBy: Self.sam, in: song).map(\.id) == [samsTake.id])
    }

    @Test func aTakeIsTurnedOffOrDeletedOnlyByItsOwnPerson() throws {
        // Arrange: a take each of Sam's and Alex's
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let samsTake = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        let alexsTake = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(samsTake, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        _ = try TakeFiles.save(alexsTake, recordedBy: Self.alex, in: song, sampleRate: 44_100)

        // Act
        try TakeFiles.setHeard(false, for: alexsTake.id, recordedBy: Self.sam, in: song)
        try TakeFiles.delete(alexsTake.id, recordedBy: Self.sam, in: song)

        // Assert: Alex's is heard and kept, as only Alex can change it
        let alexs = try TakeFiles.load(recordedBy: Self.alex, from: song, sampleRate: 44_100).kept
        #expect(alexs.map(\.take.id) == [alexsTake.id])
        #expect(alexs.first?.isHeard == true)
    }

    @Test func aPersonsTakesAreKeptInAFolderNamedForThem() {
        // Arrange
        let song = URL(filePath: "/Library/Harbor Road", directoryHint: .isDirectory)
        let id = UUID()

        // Act
        let list = TakeFiles.listFile(recordedBy: id, in: song)

        // Assert: the layout a library keeps
        #expect(
            list.path(percentEncoded: false)
                == "/Library/Harbor Road/takes/\(id.uuidString)/takes.json")
    }

    /// Saves a take of each of `people`'s, in turn, in `song`.
    private static func save(recordedBy people: [UUID], in song: URL) throws {
        for person in people {
            _ = try TakeFiles.save(
                Take(samples: tone, sourceStart: 0, speed: 1), recordedBy: person, in: song,
                sampleRate: 44_100)
        }
    }

    /// Every take goes with the song's folder: the person's own, those of
    /// the others among the people and how many they are, and the rest,
    /// of people not among them (removed), said as nobody's.
    @Test func aSongsTakesAreCountedByWhoRecordedThem() throws {
        // Arrange: Sam practicing, with Alex and Jo; one of a removed person's
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let (jo, removed) = (UUID(), UUID())
        try Self.save(recordedBy: [Self.sam, Self.sam, Self.alex, jo, removed], in: song)

        // Act
        let count = TakeFiles.count(
            in: song, practicing: Self.sam, among: [Self.sam, Self.alex, jo])

        // Assert
        #expect(count == TakeFiles.Count(all: 5, yours: 2, others: 2, otherPeople: 2))
    }

    /// Someone not among the people: removed, their takes left.
    private static let removed = UUID()

    /// Whether anyone else among the people keeps takes of a song, for the
    /// person's list to say theirs show only to them: their own, and those
    /// left of someone removed, none counted.
    @Test(arguments: [
        ([sam, sam], false), ([sam, alex], true), ([alex], true), ([], false),
        ([sam, removed], false),
    ])
    func othersTakesAreFoundBesidesTheirOwn(recorded: [UUID], isFound: Bool) throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try Self.save(recordedBy: recorded, in: song)

        // Act
        let found = TakeFiles.othersRecorded(
            besides: Self.sam, among: [Self.sam, Self.alex], in: song)

        // Assert
        #expect(found == isFound)
    }

    /// With nobody practicing, no take is said to be anyone's.
    @Test func withNobodyPracticingNoTakeIsAnyones() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try Self.save(recordedBy: [Self.sam, Self.alex, Self.alex], in: song)

        // Act
        let count = TakeFiles.count(in: song, practicing: nil, among: [Self.sam, Self.alex])

        // Assert
        #expect(count == TakeFiles.Count(all: 3, yours: 0, others: 0, otherPeople: 0))
    }
}
