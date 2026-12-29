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
        let journal = try Journal.inMemory()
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

    /// A search of the Trash that finds no song's folder there.
    private static let noneInTheTrash:
        @Sendable (Set<SongID>) async -> [SongID: SongFolderInTrash] = { _ in [:] }

    /// A search of the Trash that finds the folder of each song asked
    /// about in `folders`, moved there at `movedThereAt` as its disk
    /// says, or undated, as a disk that keeps no date says.
    private static func finding(
        _ folders: [SongID: URL], movedThereAt: Date? = nil
    ) -> @Sendable (Set<SongID>) async -> [SongID: SongFolderInTrash] {
        { songs in
            folders.filter { songs.contains($0.key) }.mapValues {
                SongFolderInTrash(folder: $0, movedThereAt: movedThereAt)
            }
        }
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

    /// A read of the library lists the songs in the Trash whose folders
    /// are still there, as it heals the records from the scan.
    @Test func aReadListsTheSongsTheTrashStillHolds() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .inTrash, trashedAt: folder)

        // Act
        let listed = try await journal.songsListed(
            among: [], scanStartedAt: Self.noon + 60, findingInTheTrashBy: Self.noneInTheTrash)

        // Assert
        #expect(listed.trashed.map(\.id) == [song])
        #expect(listed.songs.listed.isEmpty)
    }

    /// A song whose folder went to the Trash unnoted, as a crash between
    /// the move and its note leaves it, is listed in the Trash by the next
    /// read that finds its folder there, and Put Back brings it back. A
    /// song whose folder the scan found, or one already in the Trash,
    /// stays as it is, wherever a search of the Trash says it is.
    @Test func aReadListsASongTheTrashHoldsUnnoted() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)
        let found = SongID()
        try journal.begin(
            FoundSong(id: found, title: "Night Drive", recordingSeconds: 180, stemsID: UUID()),
            at: Self.noon)
        try journal.finish(found, at: Self.noon)
        let search = Self.finding([song: folder, found: folder])

        // Act: read
        let listed = try await journal.songsListed(
            among: [found], scanStartedAt: Self.noon + 60, findingInTheTrashBy: search)

        // Assert
        #expect(listed.trashed.map(\.id) == [song])
        #expect(listed.trashed.map(\.folder) == [folder])
        #expect(listed.notedInTrash == [song])
        #expect(Set(listed.songs.listed.keys) == [found])
        #expect(try journal.invariantViolations().isEmpty)

        // Act: put back
        try journal.putBack(song, at: Self.noon + 120)

        // Assert
        #expect(try journal.songs(withIDs: [song]).keys.contains(song))
    }

    /// Two windows' reads at once: the other read notes the song in the
    /// Trash as this one searches, and this one lists it there too,
    /// having noted nothing itself; the read that noted it says so, for
    /// every window to read again.
    @Test func aReadListsASongAnotherReadNotedAsItSearched() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)
        let search: @Sendable (Set<SongID>) async throws -> [SongID: SongFolderInTrash] = { _ in
            // The other window's read notes it first.
            try await MainActor.run {
                try journal.moveToTrash(song, to: folder, at: Self.noon + 30)
            }
            return [song: SongFolderInTrash(folder: folder, movedThereAt: nil)]
        }

        // Act
        let listed = try await journal.songsListed(
            among: [], scanStartedAt: Self.noon + 60, findingInTheTrashBy: search)

        // Assert
        #expect(listed.trashed.map(\.id) == [song])
        #expect(listed.notedInTrash.isEmpty)
    }

    /// A song found in the Trash unnoted is dated by its move there, as
    /// its disk keeps it, never before the journal last knew it listed:
    /// not as moved the moment it was found.
    @Test(arguments: [(moved: 30.0, since: 30.0), (moved: -3600.0, since: 0.0)])
    func aSongFoundInTheTrashIsDatedByItsMoveThere(
        afterNoon: (moved: TimeInterval, since: TimeInterval)
    ) async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)
        let search = Self.finding([song: folder], movedThereAt: Self.noon + afterNoon.moved)

        // Act
        let listed = try await journal.songsListed(
            among: [], scanStartedAt: Self.noon + 60, findingInTheTrashBy: search)

        // Assert
        #expect(listed.trashed.map(\.since) == [Self.noon + afterNoon.since])
        #expect(listed.trashed.map(\.arrival) == [.moved])
    }

    /// On a disk that keeps no date of the move, a song found in the
    /// Trash says it was found, dated by the read that found it; put
    /// back and moved there again, it says it was moved.
    @Test func aSongFoundUndatedSaysItWasFound() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)

        // Act: found
        let listed = try await journal.songsListed(
            among: [], scanStartedAt: Self.noon + 60,
            findingInTheTrashBy: Self.finding([song: folder]))

        // Assert: found
        #expect(listed.trashed.map(\.arrival) == [.found])

        // Act: put back, then moved there
        try journal.putBack(song, at: Self.noon + 120)
        try journal.moveToTrash(song, to: folder, at: Self.noon + 180)

        // Assert: moved
        #expect(try Self.inTrash(journal).map(\.arrival) == [.moved])
    }

    /// A song changed since the scan began, as a move to the Trash put
    /// back meanwhile leaves it, is as that change says, though a search
    /// of the Trash begun before it still found its folder there.
    @Test func aReadLeavesASongChangedSinceItsScanBegan() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)

        // Act
        let listed = try await journal.songsListed(
            among: [], scanStartedAt: Self.noon - 5,
            findingInTheTrashBy: Self.finding([song: folder]))

        // Assert
        #expect(listed.trashed.isEmpty)
        #expect(try Self.inTrash(journal).isEmpty)
    }

    /// A read given up as the Trash is searched throws, and notes no song
    /// it found there: a reload began meanwhile, which finds it again.
    @Test func aReadGivenUpAsTheTrashIsSearchedNotesNothing() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, song) = try Self.journal(with: .ready, trashedAt: folder)
        let read = Task {
            try await journal.songsListed(
                among: [], scanStartedAt: Self.noon + 60,
                findingInTheTrashBy: { _ in
                    // Given up as the search finishes.
                    withUnsafeCurrentTask { $0?.cancel() }
                    return [song: SongFolderInTrash(folder: folder, movedThereAt: nil)]
                })
        }

        // Act & Assert
        await #expect(throws: CancellationError.self) { try await read.value }
        #expect(try Self.inTrash(journal).isEmpty)
    }

    /// A read given up as the Trash is looked at, the look finishing
    /// still, throws: a reload began meanwhile, and the read given up
    /// shows nothing it found.
    @Test func aReadGivenUpAsTheTrashIsLookedAtThrows() async throws {
        // Arrange
        let folder = try Self.trashedFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (journal, _) = try Self.journal(with: .inTrash, trashedAt: folder)
        let read = Task {
            try await journal.songsListed(
                among: [], scanStartedAt: Self.noon + 60, findingInTheTrashBy: Self.noneInTheTrash
            ) { songs in
                // Given up past the look's last check, as it finishes.
                withUnsafeCurrentTask { $0?.cancel() }
                return songs
            }
        }

        // Act & Assert
        await #expect(throws: CancellationError.self) { try await read.value }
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
