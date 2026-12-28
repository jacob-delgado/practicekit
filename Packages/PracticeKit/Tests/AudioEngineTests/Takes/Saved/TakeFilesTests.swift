import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

/// The sounds of a song's takes, each person's in a folder of their own
/// beside it, read for the rows the journal keeps.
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
        TakeFiles.sound(of: take.id, recordedBy: sam, in: song)
    }

    /// The takes' sounds in Sam's folder of `song`.
    private static func sounds(in song: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(
            atPath: TakeFiles.folder(recordedBy: sam, in: song).path(percentEncoded: false))
    }

    @Test func aSavedTakeComesBackWhereItWasWithItsSound() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 12_345, speed: 0.75)

        // Act
        let row = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        let loaded = try #require(
            TakeFiles.load([row], recordedBy: Self.sam, from: song, sampleRate: 44_100).kept.first)

        // Assert: placed as it was; the sound within 24-bit rounding
        #expect(row.id == take.id)
        #expect(loaded.take.id == take.id)
        #expect(loaded.take.sourceStart == 12_345)
        #expect(loaded.take.speed == 0.75)
        #expect(loaded.isHeard)
        #expect(loaded.take.samples.count == take.samples.count)
        #expect(zip(loaded.take.samples, take.samples).allSatisfy { abs($0 - $1) < 0.0001 })
    }

    @Test func aSavedTakeKeepsThePitchItWasRecordedAt() throws {
        // Arrange: recorded at Key -3, 12 cents toward the tuner
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let pitch = PlayedPitch(keyShift: .down(3), tuningCorrectionSemitones: -0.12)
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1, pitch: pitch)

        // Act
        let row = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        let loaded = try #require(
            TakeFiles.load([row], recordedBy: Self.sam, from: song, sampleRate: 44_100).kept.first)

        // Assert
        #expect(row.pitch == pitch)
        #expect(loaded.take.pitch == pitch)
    }

    /// A take's sound is dated as it stopped, not as its save ended, so a
    /// take of someone removed as it was saved goes with the rest of
    /// theirs.
    @Test func aTakesSoundIsDatedAsItStopped() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        let stopped = Date(timeIntervalSince1970: 1_796_040_000)

        // Act
        let row = try TakeFiles.save(
            take, recordedBy: Self.sam, at: stopped, in: song, sampleRate: 44_100)

        // Assert
        let dated = try Self.sound(of: take, in: song)
            .resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        #expect(dated == stopped)
        #expect(row.recordedAt == stopped)
    }

    /// Try Again after a save that failed saves the same take: its sound
    /// replaces itself, never left beside a second (#466).
    @Test func aTakeSavedAgainReplacesItsOwnSound() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Act
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Assert
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    @Test func aTakeWhoseSoundIsMissingIsListedToDelete() throws {
        // Arrange: a row the journal keeps, its sound on another drive
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let row = TakeFacts(sourceStartStemFrame: 0, speed: 1, recordedAt: .now)

        // Act
        let loaded = TakeFiles.load([row], recordedBy: Self.sam, from: song, sampleRate: 44_100)

        // Assert
        #expect(loaded.kept.isEmpty)
        #expect(loaded.unplayable.map(\.id) == [row.id])
        #expect(loaded.unplayable.first?.reason == .missing)
    }

    @Test func aTakeWhoseSoundCantBeReadIsListedToDelete() throws {
        // Arrange: a take whose sound file was damaged
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        let row = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try Data("not a sound".utf8).write(to: Self.sound(of: take, in: song))

        // Act
        let loaded = TakeFiles.load([row], recordedBy: Self.sam, from: song, sampleRate: 44_100)

        // Assert
        #expect(loaded.kept.isEmpty)
        #expect(loaded.unplayable.map(\.id) == [take.id])
        #expect(loaded.unplayable.first?.reason == .unreadable)
    }

    /// A row the player can't place, past where a frame can be counted or
    /// at a speed it never plays, is listed to delete, never played.
    @Test(arguments: [
        (Int(Int32.max) + 1, 1.0), (0, 0.01), (0, 9.0),
    ])
    func aTakeThePlayerCantPlaceIsListedToDelete(start: Int, speed: Double) throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        var row = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        row.sourceStartStemFrame = start
        row.speed = speed

        // Act
        let loaded = TakeFiles.load([row], recordedBy: Self.sam, from: song, sampleRate: 44_100)

        // Assert
        #expect(loaded.kept.isEmpty)
        #expect(loaded.unplayable.first?.reason == .unreadable)
    }

    @Test func aRowsHeardStateIsTheJournals() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        var row = try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 0, speed: 1), recordedBy: Self.sam, in: song,
            sampleRate: 44_100)
        row.isHeard = false

        // Act
        let loaded = TakeFiles.load([row], recordedBy: Self.sam, from: song, sampleRate: 44_100)

        // Assert
        #expect(loaded.kept.map(\.isHeard) == [false])
    }

    @Test func reloadingSharesTheSoundOfTakesAlreadyLoaded() throws {
        // Arrange: two takes loaded, then a third recorded
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let rows = try [0, 9].map {
            try TakeFiles.save(
                Take(samples: Self.tone, sourceStart: $0, speed: 1), recordedBy: Self.sam,
                in: song, sampleRate: 44_100)
        }
        let before = TakeFiles.load(rows, recordedBy: Self.sam, from: song, sampleRate: 44_100)
            .kept
        let third = try TakeFiles.save(
            Take(samples: Self.tone, sourceStart: 99, speed: 1), recordedBy: Self.sam, in: song,
            sampleRate: 44_100)

        // Act
        let after = TakeFiles.load(
            rows + [third], recordedBy: Self.sam, from: song, sampleRate: 44_100,
            reusing: Dictionary(uniqueKeysWithValues: before.map { ($0.take.id, $0.take) })
        ).kept

        // Assert: the first two are the very takes held; only the third is read
        #expect(after.count == 3)
        #expect(after[0].take === before[0].take)
        #expect(after[1].take === before[1].take)
        #expect(after[2].take.id == third.id)
    }

    @Test func aTakeWhoseSoundCantBeDeletedSaysSo() throws {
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

        // Assert: its sound is kept, for its row to stay
        #expect(try Self.sounds(in: song) == ["\(take.id.uuidString).flac"])
    }

    @Test func aTakeWhoseSoundIsGoneIsDeletedAllTheSame() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        try FileManager.default.removeItem(at: Self.sound(of: take, in: song))

        // Act & Assert
        #expect(throws: Never.self) {
            try TakeFiles.delete(take.id, recordedBy: Self.sam, in: song)
        }
    }

    @Test func aTakeSavedAfterItsSongWasMovedToTheTrashFailsAndMakesNoFolder() throws {
        // Arrange: the song's folder is gone, as a song moved to the Trash
        let song = try Self.folder()
        try FileManager.default.removeItem(at: song)
        let take = Take(samples: Self.tone, sourceStart: 0, speed: 1)

        // Act
        #expect(throws: LibraryProblems.TakeFolderFailure.songFolderGone) {
            try TakeFiles.save(take, recordedBy: Self.sam, in: song, sampleRate: 44_100)
        }

        // Assert: no folder made again where the song was
        #expect(!FileManager.default.fileExists(atPath: song.path(percentEncoded: false)))
    }

    /// A take's sound is read from its own person's folder alone.
    @Test func onePersonsTakeIsNotPlayedForAnother() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        let samsTake = Take(samples: Self.tone, sourceStart: 0, speed: 1)

        // Act
        let row = try TakeFiles.save(samsTake, recordedBy: Self.sam, in: song, sampleRate: 44_100)

        // Assert
        #expect(
            TakeFiles.load([row], recordedBy: Self.alex, from: song, sampleRate: 44_100).kept
                .isEmpty)
    }

    @Test func aPersonsTakesAreKeptInAFolderNamedForThem() {
        // Arrange
        let song = URL(filePath: "/Library/Harbor Road", directoryHint: .isDirectory)
        let (person, take) = (UUID(), UUID())

        // Act
        let sound = TakeFiles.sound(of: take, recordedBy: person, in: song)

        // Assert: the layout a library keeps
        #expect(
            sound.path(percentEncoded: false)
                == "/Library/Harbor Road/takes/\(person.uuidString)/\(take.uuidString).flac")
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
    /// of people not among them (removed), said as nobody's. Each is
    /// counted by its sound, listed or not.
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
        #expect(count == TakeCount(all: 5, yours: 2, others: 2, otherPeople: 2))
    }

    /// A file in a person's folder named for no take is no take.
    @Test func aFileNamedForNoTakeIsntCounted() throws {
        // Arrange
        let song = try Self.folder()
        defer { try? FileManager.default.removeItem(at: song) }
        try Self.save(recordedBy: [Self.sam], in: song)
        let folder = TakeFiles.folder(recordedBy: Self.sam, in: song)
        try Data("{}".utf8).write(to: folder.appending(path: "takes.json"))
        try Data().write(to: folder.appending(path: "riff.flac"))

        // Act
        let count = TakeFiles.count(in: song, practicing: Self.sam, among: [Self.sam])

        // Assert
        #expect(count == TakeCount(all: 1, yours: 1))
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
        #expect(count == TakeCount(all: 3, yours: 0, others: 0, otherPeople: 0))
    }
}
