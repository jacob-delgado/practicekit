import Foundation
import Pipeline
import PracticeVocabulary
import Testing

/// Save Artwork Again on the import queue: a song whose new tracks are in
/// without their artwork has it saved alone, never put back in line.
struct ArtworkAgainQueueTests {
    private let first = URL(fileURLWithPath: "/Music/First.m4a")
    /// The song of the library a test's file was imported into.
    private static let song = SongID()

    /// A song saving its artwork is in the line of no import: Separate
    /// Again waits for the moment it takes.
    @Test func separateAgainIsRefusedWhileTheArtworkIsSaved() throws {
        // Arrange
        let song = SongID()
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: song, because: .unwritable, tried: .withTheTracks),
                    found: nil))
        ])
        let item = queue.items[0]
        try queue.saveArtworkAgain(item.id)

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) { try queue.separateAgain(item.id) }
        #expect(queue.items.first?.status == .savingArtwork(as: "First", of: song, found: nil))
    }

    /// Remove from List waits for the moment a song's artwork saves: the
    /// row would go with what the save comes to say.
    @Test func removeFromListIsRefusedWhileTheArtworkIsSaved() throws {
        // Arrange
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: Self.song, because: .unwritable, tried: .withTheTracks),
                    found: nil)
            )
        ])
        let item = queue.items[0]
        try queue.saveArtworkAgain(item.id)

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.saving) { try queue.leaveOut(item.id) }
        #expect(queue.items.map(\.id) == [item.id])
    }

    /// A song saving its artwork writes no tracks and takes no space: the
    /// queue has nothing to import for it, so no screen counts it as a
    /// song still to import, warns of the space its tracks took, or waits
    /// for the separator on its account.
    @Test func aSongSavingItsArtworkHasNothingLeftToImport() throws {
        // Arrange
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: Self.song, because: .unwritable, tried: .withTheTracks),
                    found: nil)
            )
        ])
        let item = queue.items[0]

        // Act
        try queue.saveArtworkAgain(item.id)

        // Assert
        #expect(queue.items.first?.status.isSettled == true)
        #expect(!queue.isBusy)
    }

    /// Save Artwork Again takes a song whose new tracks are in without
    /// their artwork to saving it, into the song of the library it is,
    /// never back in line to be separated again.
    @Test func saveArtworkAgainSavesOnlyTheArtwork() throws {
        // Arrange
        let song = SongID()
        let found = ImportFindings(tempoBPM: 120, tuningOffset: nil)
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: song, because: .unwritable, tried: .withTheTracks),
                    found: found))
        ])
        let item = queue.items[0]

        // Act
        let saving = try queue.saveArtworkAgain(item.id)

        // Assert
        #expect(saving == song)
        #expect(queue.items.first?.status == .savingArtwork(as: "First", of: song, found: found))
        #expect(queue.next == nil)
    }

    /// Its artwork saved, the song is in the library whole, as one
    /// imported; still unsaved, its row says why, the song kept.
    @Test(arguments: [
        (SongImporter.ArtworkFailure?.none, ImportQueue.Status.imported(as: "First", found: nil)),
        (
            .diskFull,
            .partlyImported(
                as: "First",
                without: .artwork(
                    of: ArtworkAgainQueueTests.song, because: .diskFull, tried: .again),
                found: nil)
        ),
    ])
    func savingTheArtworkEndsAsTheSaveWent(
        failure: SongImporter.ArtworkFailure?, ended: ImportQueue.Status
    ) throws {
        // Arrange
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: Self.song, because: .unwritable, tried: .withTheTracks),
                    found: nil)
            )
        ])
        let item = queue.items[0]
        try queue.saveArtworkAgain(item.id)

        // Act
        if let failure {
            queue.noteArtworkUnsaved(item.id, because: failure)
        } else {
            queue.noteArtworkSaved(item.id)
        }

        // Assert
        #expect(queue.items.first?.status == ended)
        #expect(queue.items.first?.songInLibrary == "First")
    }

    /// Only a song in without its artwork, from a file that still has
    /// it, has it saved again; a song saving it already waits.
    @Test(arguments: [
        ImportQueue.Status.waiting, .importing(.init()), .stopping(.init()),
        .imported(as: "First", found: nil), .alreadyInLibrary(as: "First"), .stopped,
        .failed(.unexpected), .partlyImported(as: "First", without: .details, found: nil),
        .partlyImported(
            as: "First",
            without: .artwork(of: ArtworkAgainQueueTests.song, because: .noArtwork, tried: .again),
            found: nil),
        .savingArtwork(as: "First", of: ArtworkAgainQueueTests.song, found: nil),
    ])
    func saveArtworkAgainIsRefusedWhereItWouldNotHelp(status: ImportQueue.Status) {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])
        let item = queue.items[0]

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) { try queue.saveArtworkAgain(item.id) }
        #expect(queue.items.first?.status == status)
    }

    /// A song moved out of the library, or deleted, as its artwork was
    /// saved isn't the row's any more: Import Again imports the file as a
    /// new song, and the row is finished, for Clear Finished to take.
    @Test func aSongGoneFromTheLibraryLeavesItsRowToImportAnew() throws {
        // Arrange
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: Self.song, because: .unwritable, tried: .withTheTracks),
                    found: nil))
        ])
        let item = queue.items[0]
        try queue.saveArtworkAgain(item.id)

        // Act
        queue.noteArtworkUnsaved(item.id, because: .songGone)

        // Assert
        let row = try #require(queue.items.first)
        #expect(row.songInLibrary == nil)
        #expect(row.again == .importAgain)
        #expect(row.status.canImportAgain)
        #expect(!row.status.canSaveArtworkAgain)
        #expect(row.status.isFinished)
    }

    /// A preview's row of a song gone as its artwork was saved shows it
    /// as the queue leaves it: no song in the library, Import Again.
    @Test func aRowShownWithItsSongGoneHasNoSongInTheLibrary() {
        // Act
        let item = ImportQueue.Item(
            file: first,
            status: .partlyImported(
                as: "First", without: .artwork(of: Self.song, because: .songGone, tried: .again),
                found: nil))

        // Assert
        #expect(item.songInLibrary == nil)
        #expect(item.again == .importAgain)
    }

    /// A song moved to the Trash is the library's again once put back:
    /// its row keeps Save Artwork Again, and the song.
    @Test func aSongInTheTrashKeepsItsRowToSaveTheArtwork() throws {
        // Arrange
        var queue = ImportQueue(showing: [
            .init(
                file: first,
                status: .partlyImported(
                    as: "First",
                    without: .artwork(of: Self.song, because: .unwritable, tried: .withTheTracks),
                    found: nil))
        ])
        let item = queue.items[0]
        try queue.saveArtworkAgain(item.id)

        // Act
        queue.noteArtworkUnsaved(item.id, because: .songInTheTrash)

        // Assert
        let row = try #require(queue.items.first)
        #expect(row.songInLibrary == "First")
        #expect(row.status.canSaveArtworkAgain)
        #expect(!row.status.canImportAgain)
        #expect(!row.status.isFinished)
    }

    /// What a save of artwork reports concerns only a song saving it.
    @Test func anArtworkSaveReportedForASongNotSavingItChangesNothing() {
        // Arrange
        let status = ImportQueue.Status.partlyImported(
            as: "First",
            without: .artwork(of: Self.song, because: .unwritable, tried: .withTheTracks),
            found: nil)
        var queue = ImportQueue(showing: [.init(file: first, status: status)])
        let item = queue.items[0]

        // Act
        queue.noteArtworkSaved(item.id)
        queue.noteArtworkUnsaved(item.id, because: .diskFull)

        // Assert
        #expect(queue.items.first?.status == status)
    }
}
