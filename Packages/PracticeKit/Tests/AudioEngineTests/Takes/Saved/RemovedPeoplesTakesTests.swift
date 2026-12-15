import AudioEngine
import Foundation
import Library
import Testing

/// A removed person's takes, deleted from every song, and kept listed
/// until they all are, so a deletion cut short goes on as the library
/// next opens.
struct RemovedPeoplesTakesTests {
    private static let sam = RemovedPeoplesTakes.Removed(id: UUID(), name: "Sam")
    private static let alex = UUID()

    /// A library holding `songs`, each a folder with its info, and a take
    /// of Sam's and one of Alex's in each.
    private static func library(songs: [String]) throws -> LibraryLocation {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "RemovedPeoplesTakes-\(UUID().uuidString)", directoryHint: .isDirectory)
        for song in songs {
            let songFolder = folder.appending(path: song, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(
                at: songFolder, withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: songFolder.appending(path: "info.json"))
            for person in [sam.id, alex] {
                _ = try TakeFiles.save(
                    Take(samples: [Float](repeating: 0.1, count: 4_410), sourceStart: 0, speed: 1),
                    recordedBy: person, in: songFolder, sampleRate: 44_100)
            }
        }
        return LibraryLocation(folder: folder)
    }

    /// Whether the person `id` keeps takes of `song` in `library`.
    private static func hasTakes(
        _ id: UUID, of song: String, in library: LibraryLocation
    ) -> Bool {
        !TakeFiles.list(recordedBy: id, in: library.folder.appending(path: song)).isEmpty
    }

    @Test func aRemovedPersonsTakesGoFromEverySongAndNoOneElsesDo() async throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road", "Old/Night Drive"])
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let removed = RemovedPeoplesTakes(in: library)
        try removed.add(Self.sam)

        // Act
        try await removed.delete(Self.sam)

        // Assert: Sam's gone from both, Alex's kept, and Sam no longer listed
        for song in ["Harbor Road", "Old/Night Drive"] {
            #expect(!Self.hasTakes(Self.sam.id, of: song, in: library), "\(song)")
            #expect(Self.hasTakes(Self.alex, of: song, in: library), "\(song)")
        }
        #expect(try removed.waiting().isEmpty)
    }

    @Test func aRemovedPersonIsListedInTheLibraryUntilTheirTakesAreDeleted() throws {
        // Arrange
        let library = try Self.library(songs: ["Harbor Road"])
        defer { try? FileManager.default.removeItem(at: library.folder) }

        // Act: noted twice, as Try Again notes them again
        try RemovedPeoplesTakes(in: library).add(Self.sam)
        try RemovedPeoplesTakes(in: library).add(Self.sam)

        // Assert: listed once, read again as the library next opens
        #expect(try RemovedPeoplesTakes(in: library).waiting() == [Self.sam])
    }

    @Test func aLibraryThatIsntThereDeletesNothing() async throws {
        // Arrange: noted, then the library's drive disconnected
        let library = try Self.library(songs: ["Harbor Road"])
        let removed = RemovedPeoplesTakes(in: library)
        try removed.add(Self.sam)
        try FileManager.default.removeItem(at: library.folder)

        // Act & Assert: never taken for a library with no songs
        await #expect(throws: RemovedPeoplesTakes.DeleteFailure.libraryGone) {
            try await removed.delete(Self.sam)
        }
    }

    @Test func aFolderThatCantBeOpenedIsNamedAndTheRestAreDeleted() async throws {
        // Arrange: Night Drive's folder of songs can't be opened
        let library = try Self.library(songs: ["Harbor Road", "Old/Night Drive"])
        let old = library.folder.appending(path: "Old").path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: old)
            try? FileManager.default.removeItem(at: library.folder)
        }
        let removed = RemovedPeoplesTakes(in: library)
        try removed.add(Self.sam)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: old)

        // Act
        var unopened: [String] = []
        do {
            try await removed.delete(Self.sam)
        } catch let failure as LibraryProblems.FoldersNotOpened {
            unopened = failure.folders
        }

        // Assert: the folder named, Harbor Road's deleted, Sam still listed
        #expect(unopened == ["Old"])
        #expect(!Self.hasTakes(Self.sam.id, of: "Harbor Road", in: library))
        #expect(try removed.waiting() == [Self.sam])
    }

    @Test func aSongWhoseTakesCantBeDeletedIsNamedAndKeepsThemListed() async throws {
        // Arrange: Harbor Road's takes folder can't be changed
        let library = try Self.library(songs: ["Harbor Road"])
        let takes = library.folder.appending(path: "Harbor Road/takes")
            .path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: takes)
            try? FileManager.default.removeItem(at: library.folder)
        }
        let removed = RemovedPeoplesTakes(in: library)
        try removed.add(Self.sam)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: takes)

        // Act
        var notReached: [String] = []
        do {
            try await removed.delete(Self.sam)
        } catch let failure as LibraryProblems.FoldersNotOpened {
            notReached = failure.folders
        }

        // Assert
        #expect(notReached == ["Harbor Road"])
        #expect(try removed.waiting() == [Self.sam])
    }
}
