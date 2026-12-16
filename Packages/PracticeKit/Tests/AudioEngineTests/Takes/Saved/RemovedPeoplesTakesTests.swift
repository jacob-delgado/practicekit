import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

/// A removed person's takes, deleted from every song, and the person kept
/// on record in the library for good, so takes of theirs found later are
/// deleted as the library next opens; never anyone's among the people.
struct RemovedPeoplesTakesTests {
    /// Removed an hour from now: after every take the tests save, and
    /// every file, whenever they run.
    private static let removal = Date.now.addingTimeInterval(3_600)
    private static let sam = RemovedPeoplesTakes.Removed(
        id: UUID(), name: "Sam", removedAt: removal)
    private static let alex = UUID()
    private static let me = UUID()

    /// A library holding `songs`, each a folder with its info, and a take
    /// of Sam's and one of Alex's in each.
    private static func library(songs: [String]) throws -> LibraryLocation {
        let library = LibraryLocation(
            folder: FileManager.default.temporaryDirectory.appending(
                path: "RemovedPeoplesTakes-\(UUID().uuidString)", directoryHint: .isDirectory))
        for song in songs {
            try addSong(song, recordedBy: [sam.id, alex], to: library)
        }
        return library
    }

    /// The songs the tests title, each with an ID of its own.
    private static let ids = [
        "Harbor Road": SongID(), "Night Drive": SongID(), "Low Tide": SongID(),
    ]

    /// The songs' titles, as the journal knows them.
    private static let titles = Dictionary(uniqueKeysWithValues: ids.map { ($0.value, $0.key) })

    /// The folder in `library` of the song titled `song`.
    private static func folder(of song: String, in library: LibraryLocation) -> URL {
        SongFolder.folder(of: ids[song] ?? SongID(), in: library)
    }

    /// Adds the song titled `song` to `library`, its folder, with a take of
    /// each of `people`'s.
    private static func addSong(
        _ song: String, recordedBy people: [UUID], to library: LibraryLocation
    ) throws {
        let songFolder = folder(of: song, in: library)
        try FileManager.default.createDirectory(at: songFolder, withIntermediateDirectories: true)
        for person in people {
            _ = try TakeFiles.save(
                Take(samples: [Float](repeating: 0.1, count: 4_410), sourceStart: 0, speed: 1),
                recordedBy: person, in: songFolder, sampleRate: 44_100)
        }
    }

    /// Whether the person `id` keeps takes of `song` in `library`.
    private static func hasTakes(
        _ id: UUID, of song: String, in library: LibraryLocation
    ) -> Bool {
        !TakeFiles.list(recordedBy: id, in: folder(of: song, in: library)).isEmpty
    }

    /// Before someone is removed, the takes that go with them are counted,
    /// to say how many: theirs in every song, no one else's.
    @Test func theTakesThatGoWithSomeoneAreCountedFirst() async throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road", "Night Drive"])
        defer { try? FileManager.default.removeItem(at: library.folder) }

        // Act
        let count = await RemovedPeoplesTakes(in: library).count(recordedBy: Self.sam.id)

        // Assert
        #expect(count == 2)
    }

    /// A library that can't be read counts nothing, rather than none.
    @Test func takesInALibraryThatIsntThereAreNotCounted() async {
        // Arrange
        let library = LibraryLocation(
            folder: FileManager.default.temporaryDirectory.appending(path: "Gone-\(UUID())"))

        // Act
        let count = await RemovedPeoplesTakes(in: library).count(recordedBy: Self.sam.id)

        // Assert
        #expect(count == nil)
    }

    @Test func aRemovedPersonsTakesGoFromEverySongAndNoOneElsesDo() async throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road", "Night Drive"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        try await removed.delete(Self.sam, titles: Self.titles)

        // Assert: Sam's gone from both, Alex's kept
        for song in ["Harbor Road", "Night Drive"] {
            #expect(!Self.hasTakes(Self.sam.id, of: song, in: library), "\(song)")
            #expect(Self.hasTakes(Self.alex, of: song, in: library), "\(song)")
        }
    }

    /// The common case: most songs hold none of a removed person's takes.
    @Test func aSongWithNoneOfTheirTakesIsPassedOver() async throws {
        // Arrange: Night Drive has only Alex's takes, Low Tide none at all
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        try Self.addSong("Night Drive", recordedBy: [Self.alex], to: library)
        try Self.addSong("Low Tide", recordedBy: [], to: library)
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        try await removed.delete(Self.sam, titles: Self.titles)

        // Assert
        #expect(!Self.hasTakes(Self.sam.id, of: "Harbor Road", in: library))
        #expect(Self.hasTakes(Self.alex, of: "Night Drive", in: library))
    }

    @Test func aRemovedPersonStaysOnRecordOnceTheirTakesAreDeleted() async throws {
        // Arrange: noted twice, as Try Again notes them again
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        _ = try RemovedPeoplesTakes(in: library).add(Self.sam)
        _ = try RemovedPeoplesTakes(in: library).add(Self.sam)

        // Act
        try await RemovedPeoplesTakes(in: library).delete(Self.sam, titles: Self.titles)

        // Assert: on record once, read again as the library next opens
        #expect(try RemovedPeoplesTakes(in: library).toDelete(sparing: [Self.me]) == [Self.sam])
    }

    /// A take of theirs can turn up after the deletion: in a song dragged
    /// back from the Trash, as Move to Trash says to bring one back.
    @Test func theirTakesFoundAfterTheDeletionGoTheNextTime() async throws {
        // Arrange: Sam's takes deleted, then a song holding one put back
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)
        try await removed.delete(Self.sam, titles: Self.titles)
        try Self.addSong("Night Drive", recordedBy: [Self.sam.id], to: library)

        // Act: the library opens again
        for person in try removed.toDelete(sparing: [Self.me]) {
            try await removed.delete(person, titles: Self.titles)
        }

        // Assert
        #expect(!Self.hasTakes(Self.sam.id, of: "Night Drive", in: library))
    }

    /// Someone removed, then restored and removed again, loses what they
    /// recorded in between too.
    @Test func someoneRemovedAgainIsOnRecordFromTheLaterRemoval() throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        let again = RemovedPeoplesTakes.Removed(
            id: Self.sam.id, name: "Sam", removedAt: Self.removal.addingTimeInterval(600))
        _ = try removed.add(Self.sam)

        // Act
        _ = try removed.add(again)

        // Assert
        #expect(try removed.toDelete(sparing: [Self.me]) == [again])
    }

    /// Someone restored on another Mac, under the ID they had, records
    /// into a library this Mac shares: what they record since their
    /// removal here is never deleted here, only what they recorded before.
    @Test func takesRecordedSinceTheRemovalAreKept() async throws {
        // Arrange: a take of Sam's recorded a minute after the removal
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let harborRoad = Self.folder(of: "Harbor Road", in: library)
        let since = Take(samples: [Float](repeating: 0.1, count: 4_410), sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(
            since, recordedBy: Self.sam.id, at: Self.removal.addingTimeInterval(60),
            in: harborRoad, sampleRate: 44_100)
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        try await removed.delete(Self.sam, titles: Self.titles)

        // Assert: the take from before gone, the one since kept, its sound too
        let listed = TakeFiles.list(recordedBy: Self.sam.id, in: harborRoad)
        #expect(listed.map(\.id) == [since.id])
        #expect(
            listed.allSatisfy {
                FileManager.default.fileExists(atPath: $0.file.path(percentEncoded: false))
            })
    }

    /// All of theirs in their folder from before the removal goes, a list
    /// of takes set aside as damaged too, and the folder once it's empty.
    @Test func theirFolderGoesOnceNothingIsLeftInIt() async throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let theirs = TakeFiles.folder(
            recordedBy: Self.sam.id, in: Self.folder(of: "Harbor Road", in: library))
        try Data("[".utf8).write(to: theirs.appending(path: "takes.damaged.json"))
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        try await removed.delete(Self.sam, titles: Self.titles)

        // Assert
        #expect(!FileManager.default.fileExists(atPath: theirs.path(percentEncoded: false)))
    }

    /// Nobody among the people has their takes deleted: one restored from
    /// a backup under the ID they had when removed, or one whose removal
    /// failed once they were on record.
    @Test func anyoneAmongThePeopleIsSpared() throws {
        // Arrange: Sam and Alex removed, then Alex back
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)
        _ = try removed.add(
            RemovedPeoplesTakes.Removed(id: Self.alex, name: "Alex", removedAt: Self.removal))

        // Act
        let toDelete = try removed.toDelete(sparing: [Self.me, Self.alex])

        // Assert
        #expect(toDelete == [Self.sam])
    }

    /// A record that can't be read as one is set aside, never saved over,
    /// and the removal goes on from a record begun anew.
    @Test func aDamagedRecordNeverBlocksARemoval() throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        try FileManager.default.createDirectory(
            at: removed.recordFile.deletingLastPathComponent(), withIntermediateDirectories: false)
        try Data("{".utf8).write(to: removed.recordFile)

        // Act
        let setAside = try removed.add(Self.sam)

        // Assert: said as set aside, kept, and Sam on the record begun anew
        #expect(setAside == "removed-people.damaged.json")
        let kept = removed.recordFile.deletingLastPathComponent().appending(
            path: "removed-people.damaged.json")
        #expect(try Data(contentsOf: kept) == Data("{".utf8))
        #expect(try removed.toDelete(sparing: [Self.me]) == [Self.sam])
    }

    /// A damaged record found as the library opens is set aside, said once:
    /// the next look finds no one on record.
    @Test func aDamagedRecordFoundAsTheLibraryOpensIsSaidOnce() throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        try FileManager.default.createDirectory(
            at: removed.recordFile.deletingLastPathComponent(), withIntermediateDirectories: false)
        try Data("{".utf8).write(to: removed.recordFile)

        // Act & Assert: set aside, then nobody on record
        #expect(throws: SongFile.Failure.damaged(setAside: "removed-people.damaged.json")) {
            try removed.toDelete(sparing: [Self.me])
        }
        #expect(try removed.toDelete(sparing: [Self.me]).isEmpty)
    }

    /// No people read means none known: anyone on record could be back.
    @Test func nobodysTakesAreDeletedUntilThePeopleAreRead() throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        let toDelete = try removed.toDelete(sparing: [])

        // Assert
        #expect(toDelete.isEmpty)
    }
}

/// When a deletion can't finish: what is kept, and what is named, for the
/// next opening to try again.
extension RemovedPeoplesTakesTests {
    /// A list of theirs that isn't one can't say when each take was
    /// recorded, so everything of theirs goes by its file's date, as with
    /// no list, the list too: what's from before the removal goes, and
    /// what's from since, someone restored elsewhere recording, is kept.
    /// Nothing is left to say.
    @Test func aDamagedListOfTheirsLeavesTheirFilesToGoByTheirDates() async throws {
        // Arrange: Sam's list damaged, and a second take's sound from since
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let harborRoad = Self.folder(of: "Harbor Road", in: library)
        let theirs = TakeFiles.folder(recordedBy: Self.sam.id, in: harborRoad)
        let since = Take(samples: [Float](repeating: 0.1, count: 4_410), sourceStart: 0, speed: 1)
        _ = try TakeFiles.save(since, recordedBy: Self.sam.id, in: harborRoad, sampleRate: 44_100)
        let sinceSound = "\(since.id.uuidString).flac"
        try FileManager.default.setAttributes(
            [.modificationDate: Self.removal.addingTimeInterval(60)],
            ofItemAtPath: theirs.appending(path: sinceSound).path(percentEncoded: false))
        try Data("{".utf8).write(to: theirs.appending(path: "takes.json"))
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        try await removed.delete(Self.sam, titles: Self.titles)

        // Assert
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: theirs.path(percentEncoded: false))
                == [sinceSound])
    }

    /// A list of theirs that can't be read, which may be for a moment,
    /// can't say when each take was recorded, so nothing of theirs in the
    /// song goes: the song is named, and the next opening tries again.
    /// Every other song's go.
    @Test func aListOfTheirsThatCantBeReadKeepsEverythingOfTheirs() async throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road", "Night Drive"])
        let theirs = TakeFiles.folder(
            recordedBy: Self.sam.id, in: Self.folder(of: "Harbor Road", in: library))
        let list = theirs.appending(path: "takes.json").path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: list)
            try? FileManager.default.removeItem(at: library.folder)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: list)
        let before = try FileManager.default.contentsOfDirectory(
            atPath: theirs.path(percentEncoded: false)
        ).sorted()
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)

        // Act
        let error = await #expect(throws: LibraryProblems.TakesNotDeleted.self) {
            try await removed.delete(Self.sam, titles: Self.titles)
        }

        // Assert: Harbor Road named, all of Sam's in it kept, Night Drive's gone
        guard case .foldersLeft(let left) = error?.cause else {
            Issue.record("Harbor Road is named")
            return
        }
        #expect(left.map(\.song) == ["Harbor Road"])
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: theirs.path(percentEncoded: false))
                .sorted() == before)
        #expect(!Self.hasTakes(Self.sam.id, of: "Night Drive", in: library))
        #expect(try removed.toDelete(sparing: [Self.me]) == [Self.sam])
    }

    @Test func aLibraryThatIsntThereDeletesNothing() async throws {
        // Arrange: noted, then the library's drive disconnected
        let library = try Self.library(songs: ["Harbor Road"])
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)
        try FileManager.default.removeItem(at: library.folder)

        // Act & Assert: never taken for a library with no songs
        await #expect(throws: LibraryProblems.TakesNotDeleted(of: "Sam", .libraryNotReached)) {
            try await removed.delete(Self.sam, titles: Self.titles)
        }
    }

    /// A folder that can't be opened is the library's list's to say; its
    /// songs are seen to as the library next opens.
    @Test func aFolderThatCantBeOpenedIsLeftForTheNextTime() async throws {
        // Arrange: Night Drive's folder can't be opened
        let library = try Self.library(songs: ["Harbor Road", "Night Drive"])
        let old = Self.folder(of: "Night Drive", in: library).path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old)
            try? FileManager.default.removeItem(at: library.folder)
        }
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: old)

        // Act: deleted, then the folder opens, and the library opens again
        try await removed.delete(Self.sam, titles: Self.titles)
        let harborRoadsDeleted = !Self.hasTakes(Self.sam.id, of: "Harbor Road", in: library)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old)
        for person in try removed.toDelete(sparing: [Self.me]) {
            try await removed.delete(person, titles: Self.titles)
        }

        // Assert
        #expect(harborRoadsDeleted)
        #expect(!Self.hasTakes(Self.sam.id, of: "Night Drive", in: library))
    }

    /// The folder of their takes that couldn't be deleted is named by its
    /// song's title, as the library lists it, and given for Show in Finder
    /// to select.
    @Test func aSongWhoseTakesCantBeDeletedIsNamed() async throws {
        // Arrange: Sam's folder of Night Drive's takes can't be changed
        let library = try Self.library(songs: ["Night Drive", "Harbor Road"])
        let theirs = TakeFiles.folder(
            recordedBy: Self.sam.id, in: Self.folder(of: "Night Drive", in: library))
        let locked = theirs.path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked)
            try? FileManager.default.removeItem(at: library.folder)
        }
        let removed = RemovedPeoplesTakes(in: library)
        _ = try removed.add(Self.sam)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked)

        // Act
        var cause: LibraryProblems.TakesNotDeleted.Cause?
        do {
            try await removed.delete(Self.sam, titles: Self.titles)
        } catch {
            cause = error.cause
        }

        // Assert: the temporary folder's link, as the scan finds it, aside
        guard case .foldersLeft(let left) = cause else {
            Issue.record("Not said as takes left: \(String(describing: cause))")
            return
        }
        #expect(left.map(\.song) == ["Night Drive"])
        #expect(
            left.map { $0.folder.resolvingSymlinksInPath() } == [theirs.resolvingSymlinksInPath()])
        #expect(!Self.hasTakes(Self.sam.id, of: "Harbor Road", in: library))
    }

    /// As the library opens, everyone on record is deleted from one read of
    /// the songs: what couldn't be deleted is each person's own failure,
    /// and everyone else's takes go.
    @Test func everyoneOnRecordGoesTogetherEachFailingAlone() async throws {
        // Arrange: Jo's folder of Harbor Road's takes can't be changed
        let library = try Self.library(songs: ["Harbor Road", "Night Drive"])
        let jo = RemovedPeoplesTakes.Removed(id: UUID(), name: "Jo", removedAt: Self.removal)
        let harborRoad = Self.folder(of: "Harbor Road", in: library)
        try Self.addSong("Harbor Road", recordedBy: [jo.id], to: library)
        let locked = TakeFiles.folder(recordedBy: jo.id, in: harborRoad).path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked)
            try? FileManager.default.removeItem(at: library.folder)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked)
        let removed = RemovedPeoplesTakes(in: library)

        // Act
        let failures = await removed.delete([Self.sam, jo], titles: Self.titles)

        // Assert
        #expect(failures.keys.sorted() == [jo.id])
        guard case .foldersLeft(let left) = failures[jo.id]?.cause else {
            Issue.record("Jo's Harbor Road is named")
            return
        }
        #expect(failures[jo.id]?.person == "Jo")
        #expect(left.map(\.song) == ["Harbor Road"])
        for song in ["Harbor Road", "Night Drive"] {
            #expect(!Self.hasTakes(Self.sam.id, of: song, in: library), "\(song)")
            #expect(Self.hasTakes(Self.alex, of: song, in: library), "\(song)")
        }
    }

    @Test func everyoneOnRecordIsLeftWhileTheLibraryIsntThere() async throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        let jo = RemovedPeoplesTakes.Removed(id: UUID(), name: "Jo", removedAt: Self.removal)
        try FileManager.default.removeItem(at: library.folder)

        // Act
        let failures = await RemovedPeoplesTakes(in: library).delete(
            [Self.sam, jo], titles: Self.titles)

        // Assert
        #expect(
            failures == [
                Self.sam.id: .init(of: "Sam", .libraryNotReached),
                jo.id: .init(of: "Jo", .libraryNotReached),
            ])
    }
}
