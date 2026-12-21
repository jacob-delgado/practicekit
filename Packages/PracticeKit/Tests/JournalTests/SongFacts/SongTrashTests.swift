import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// A song moved to the Trash and put back: listed in the Trash while its
/// folder is there, its history kept and named by its title throughout.
@MainActor
struct SongTrashTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_342_400)

    /// Where a song's state starts, for the commands' table.
    enum Start: CaseIterable, Sendable {
        case unknown, importing, ready, inTrash
    }

    /// A journal with Harbor Road as `start` says, and its ID.
    private static func journal(
        with start: Start, trashedAt folder: URL
    ) throws -> (
        Journal, SongID
    ) {
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        let found = FoundSong(
            id: song, title: "Harbor Road", recordingSeconds: 214.5, stemsID: UUID())
        if start != .unknown { try journal.begin(found, at: noon) }
        if start == .ready || start == .inTrash { try journal.finish(song, at: noon) }
        if start == .inTrash { try journal.moveToTrash(song, to: folder, at: noon) }
        return (journal, song)
    }

    /// The songs `journal` has in the Trash, as a scan of a library
    /// without their folders reads them.
    private static func inTrash(_ journal: Journal) throws -> [TrashedSong] {
        try journal.syncSongs([], scanStartedAt: noon).inTrash
    }

    /// A folder standing in for the song's in the Trash.
    private static func trashedFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "SongTrashTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Moved to the Trash, a song leaves the library's list for the
    /// Trash's while its folder is there, and leaves both once the Trash
    /// is emptied; its history keeps its title throughout.
    @Test func aSongInTheTrashIsListedThereWhileItsFolderIs() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)

        // Act: moved
        try journal.moveToTrash(song, to: folder, at: Self.noon + 60)

        // Assert
        let trashed = TrashedSong(
            id: song, title: "Harbor Road", since: Self.noon + 60, folder: folder)
        #expect(try Self.inTrash(journal) == [trashed])
        #expect(try await TrashedSong.stillHeld(try Self.inTrash(journal)) == [trashed])
        #expect(try journal.songs(withIDs: [song]).isEmpty)
        #expect(try journal.songTitles()[song] == "Harbor Road")
        #expect(try journal.invariantViolations().isEmpty)

        // Act: the Trash emptied
        try FileManager.default.removeItem(at: folder)

        // Assert: still in the Trash, as far as the journal knows
        #expect(try Self.inTrash(journal) == [trashed])
        #expect(try await TrashedSong.stillHeld(try Self.inTrash(journal)).isEmpty)
        #expect(try journal.songs(withIDs: [song]).isEmpty)
        #expect(try journal.songTitles()[song] == "Harbor Road")
    }

    /// A check of the Trash given up, as a window's list read again gives
    /// up the read before it, throws rather than say which folders are
    /// there, with songs in the Trash or none, so the read given up shows
    /// nothing it found.
    @Test func aCheckOfTheTrashGivenUpThrows() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, _) = try Self.journal(with: .inTrash, trashedAt: folder)
        let inTrash = try Self.inTrash(journal)
        let checks = [
            Task { try await TrashedSong.stillHeld(inTrash) },
            Task { try await TrashedSong.stillHeld([]) },
        ]

        // Act
        for check in checks { check.cancel() }

        // Assert
        for check in checks {
            await #expect(throws: CancellationError.self) { try await check.value }
        }
    }

    /// Put back, a song is listed in the library again and no more in
    /// the Trash.
    @Test func aSongPutBackIsListedAgain() throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .inTrash, trashedAt: folder)

        // Act
        try journal.putBack(song, at: Self.noon + 60)

        // Assert
        #expect(try journal.songs(withIDs: [song]).keys.contains(song))
        #expect(try Self.inTrash(journal).isEmpty)
        #expect(try journal.invariantViolations().isEmpty)
    }

    /// A folder dragged back from the Trash into the library is found
    /// ready by the next scan, and named nowhere as a song without
    /// details; a scan begun before the move leaves the song in the Trash.
    @Test func aFolderDraggedBackIsFoundReady() throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .inTrash, trashedAt: folder)

        // Act: a scan begun before the move
        try journal.syncSongs([song], scanStartedAt: Self.noon - 5)

        // Assert
        #expect(try journal.songs(withIDs: [song]).isEmpty)

        // Act: one begun after it
        let withoutDetails = try journal.syncSongs(
            [song], scanStartedAt: Self.noon + 5
        ).withoutDetails

        // Assert
        #expect(withoutDetails.isEmpty)
        #expect(try journal.songs(withIDs: [song]).keys.contains(song))
        #expect(try Self.inTrash(journal).isEmpty)
    }

    /// A start, with what Move to Trash and Put Back refuse there, nil
    /// where they apply.
    struct Commands: Sendable {
        let start: Start
        let trashRefusal: Journal.Failure?
        let putBackRefusal: Journal.Failure?
    }

    nonisolated static let commands = [
        Commands(start: .unknown, trashRefusal: .songUnknown, putBackRefusal: .songUnknown),
        Commands(start: .importing, trashRefusal: .songUnknown, putBackRefusal: .songNotInTrash),
        Commands(start: .ready, trashRefusal: nil, putBackRefusal: .songNotInTrash),
        Commands(start: .inTrash, trashRefusal: .songUnknown, putBackRefusal: nil),
    ]

    /// Only a song listed in the library goes to the Trash, and only one
    /// in the Trash is put back; every other command is refused and
    /// changes nothing.
    @Test(arguments: commands)
    func trashAndPutBackApplyOnlyWhereTheySay(_ commands: Commands) throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: commands.start, trashedAt: folder)
        let trashedBefore = try Self.inTrash(journal)

        // Act & Assert
        if let trashRefusal = commands.trashRefusal {
            #expect(throws: trashRefusal) { try journal.moveToTrash(song, to: folder) }
            #expect(try Self.inTrash(journal) == trashedBefore)
        }
        if let putBackRefusal = commands.putBackRefusal {
            #expect(throws: putBackRefusal) { try journal.putBack(song) }
            #expect(try Self.inTrash(journal) == trashedBefore)
        }
        #expect(try journal.invariantViolations().isEmpty)
    }
}
