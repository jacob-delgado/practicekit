import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Separation
import Testing

struct ImportQueueTests {
    private let first = URL(fileURLWithPath: "/Music/First.m4a")
    private let second = URL(fileURLWithPath: "/Music/Second.m4a")

    @Test func songsAreImportedInTheOrderTheyWereAdded() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { _ in nil }
        let firstItem = try queue.beginRequired()

        // Act
        queue.noteImported(firstItem.id, as: "First")

        // Assert
        #expect(firstItem.file == first)
        #expect(queue.next?.file == second)
    }

    @Test func nothingElseBeginsWhileASongIsImporting() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { _ in nil }

        // Act
        let importing = try queue.beginRequired()

        // Assert
        #expect(importing.status == .importing(ImportQueue.Progress()))
        #expect(queue.next == nil)
        #expect(queue.beginNext() == nil)
    }

    @Test func nothingElseBeginsWhileASongIsStopping() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { _ in nil }
        let importing = try queue.beginRequired()

        // Act
        try queue.askToStop(importing.id)

        // Assert
        #expect(queue.beginNext() == nil)
    }

    @Test func aSongTheLibraryHasIsSkippedAndNamed() {
        // Arrange
        var queue = ImportQueue()

        // Act: the library has First as "First 2", beside another First
        queue.add([first, second]) { $0 == first ? "First 2" : nil }

        // Assert
        #expect(queue.items.map(\.status) == [.alreadyInLibrary(as: "First 2"), .waiting])
        #expect(queue.items.map(\.songInLibrary) == ["First 2", nil])
        #expect(queue.next?.file == second)
    }

    @Test func aSongAlreadyInLineIsNotAddedTwice() {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }

        // Act
        queue.add([first, second]) { _ in nil }

        // Assert
        #expect(queue.items.map(\.file) == [first, second])
    }

    @Test func eachSongCarriesTheSpaceItsTracksWillTake() {
        // Arrange
        var queue = ImportQueue()
        let notes = URL(fileURLWithPath: "/Music/Notes.pdf")

        // Act
        queue.add([first, notes], songInLibrary: { _ in nil }, estimate: { _ in 96_000_000 })

        // Assert: none for a file that won't be imported
        #expect(queue.items.map(\.estimate) == [96_000_000, nil])
    }

    @Test func aFileThatIsntAudioIsListedAsFailedForGood() {
        // Arrange
        var queue = ImportQueue()
        let notes = URL(fileURLWithPath: "/Music/Notes.pdf")

        // Act
        queue.add([notes, first]) { _ in nil }

        // Assert
        #expect(queue.items.map(\.status) == [.failed(.notAudio), .waiting])
        #expect(queue.next?.file == first)
    }

    @Test func whatTheImportReportsReachesTheSongImporting() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        let info = ImportFindings(tempoBPM: 92, tuningOffset: nil)

        // Act
        queue.reach(.saving, for: song.id)
        queue.noteFound(info, for: song.id)
        queue.noteSaved(.drums, for: song.id)

        // Assert
        #expect(
            queue.items.first?.status
                == .importing(.init(stage: .saving, found: info, savedStems: [.drums])))
    }

    @Test func whatTheImportReportsReachesASongStoppingToo() throws {
        // Arrange: Stop pressed, the work not ended
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        try queue.askToStop(song.id)

        // Act
        queue.reach(.separating(0.5), for: song.id)

        // Assert
        #expect(queue.items.first?.status == .stopping(.init(stage: .separating(0.5))))
    }

    @Test func aReportAfterTheSongEndedChangesNothing() throws {
        // Arrange: stopped, a report on its way
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        queue.noteStopped(song.id)

        // Act
        queue.reach(.saving, for: song.id)
        queue.noteFound(ImportFindings(tempoBPM: 92, tuningOffset: nil), for: song.id)
        queue.noteSaved(.drums, for: song.id)
        queue.noteImported(song.id, as: "First")
        queue.noteFailed(song.id, because: .unexpected)

        // Assert
        #expect(queue.items.first?.status == .stopped)
    }

    @Test func aReportForASongWaitingChangesNothing() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try #require(queue.items.first)

        // Act
        queue.reach(.analyzing, for: song.id)
        queue.noteImported(song.id, as: "First")

        // Assert
        #expect(queue.items.first?.status == .waiting)
    }

    @Test func whatWasFoundStaysWithTheSongImported() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        let info = ImportFindings(tempoBPM: 92, tuningOffset: nil)
        queue.noteFound(info, for: song.id)

        // Act
        queue.noteImported(song.id, as: "First")

        // Assert
        #expect(queue.items.first?.status == .imported(as: "First", found: info))
    }

    @Test func importingAgainBeginsFromNothingFound() throws {
        // Arrange: found and saved once, then stopped
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        queue.noteFound(ImportFindings(tempoBPM: 92, tuningOffset: nil), for: song.id)
        queue.noteSaved(.drums, for: song.id)
        queue.noteStopped(song.id)
        try queue.importAgain(song.id)

        // Act
        let again = try queue.beginRequired()

        // Assert
        #expect(again.status == .importing(ImportQueue.Progress()))
    }

    @Test func concernsAreNotedOnTheSong() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try #require(queue.items.first)

        // Act
        queue.noteConcerns([.mono], for: song.id)

        // Assert
        #expect(queue.items.first?.concerns == [.mono])
    }

    @Test func concernsForASongLeftOutAreDropped() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try #require(queue.items.first)
        try queue.leaveOut(song.id)

        // Act
        queue.noteConcerns([.mono], for: song.id)

        // Assert
        #expect(queue.items.isEmpty)
    }

    @Test func aSongThatFailsSaysWhy() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: .diskFull)

        // Assert
        #expect(queue.items.first?.status == .failed(.diskFull))
    }

    @Test func aSongStoppingThatFailsIsStopped() throws {
        // Arrange: Stop pressed
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        try queue.askToStop(song.id)

        // Act: its work ends in an error, not a cancel
        queue.noteFailed(song.id, because: .unexpected)

        // Assert
        #expect(queue.items.first?.status == .stopped)
    }

    @Test(arguments: [false, true])
    func aSongWhoseTracksAreInWithoutAllElseIsSaidSoEvenAsItStops(stopping: Bool) throws {
        // Arrange: importing; Stop pressed too late, or not
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        let songID = SongID()
        if stopping { try queue.askToStop(song.id) }

        // Act: its new tracks in, its artwork not saved
        queue.notePartlyImported(
            song.id, as: "First",
            without: .artwork(of: songID, because: .unwritable, tried: .withTheTracks))

        // Assert: in the library, never "as it was", with its command to
        // save the artwork alone, in a moment, never separating it again
        let item = try #require(queue.items.first)
        #expect(
            item.status
                == .partlyImported(
                    as: "First",
                    without: .artwork(of: songID, because: .unwritable, tried: .withTheTracks),
                    found: nil))
        #expect(item.status.canSaveArtworkAgain)
        #expect(!item.status.canImportAgain)
    }

    /// A new song had no tracks before, never "new" ones, and only its
    /// journal record wasn't marked ready, as the journal couldn't save:
    /// opening it again lists the song, so it isn't sent to separate
    /// again, and the journal's own screen, which a save that failed
    /// brings, has the Try Again that opens it.
    @Test func aNewSongInWithoutItsDetailsSaysWhyAndHowItsAdded() {
        // Act
        let sentence = SongImporter.Unsaved.details.explanation

        // Assert
        #expect(
            sentence
                == "The song's tracks are in, but it couldn't be added to your songs while your "
                + "practice history can't be saved. Once Try Again opens your practice history, "
                + "the song is added.")
    }

    /// Save Artwork Again saves a song's artwork, unless its file has
    /// none now, but not a new song's ready mark, which the journal
    /// saves: without it, the song is finished with, nothing on its row
    /// to try. Separating it again would only make the same tracks.
    @Test(arguments: [
        (SongImporter.Unsaved.details, false),
        (.artwork(of: SongID(), because: .unwritable, tried: .withTheTracks), true),
        (.artwork(of: SongID(), because: .noArtwork, tried: .withTheTracks), false),
    ])
    func aPartlyImportedSongOffersSaveArtworkAgainOnlyWhereItSavesWhatIsMissing(
        unsaved: SongImporter.Unsaved, offered: Bool
    ) {
        // Arrange
        let status = ImportQueue.Status.partlyImported(as: "First", without: unsaved, found: nil)

        // Act & Assert
        #expect(status.canSaveArtworkAgain == offered)
        #expect(!status.canImportAgain)
        #expect(status.isFinished == !offered)
    }

    /// A song whose file had no artwork offers its own Choose Artwork…:
    /// its row is read on Import, where no song is chosen for Song ›
    /// Choose Artwork… to act on.
    @Test(arguments: [
        (SongImporter.ArtworkFailure.noArtwork, true), (.unwritable, false), (.songGone, false),
    ])
    func onlyASongWhoseFileHadNoArtworkOffersChoosingIt(
        failure: SongImporter.ArtworkFailure, offered: Bool
    ) {
        // Arrange
        let song = SongID()
        let status = ImportQueue.Status.partlyImported(
            as: "First", without: .artwork(of: song, because: failure, tried: .again), found: nil)

        // Act & Assert
        #expect(status.songWithoutArtwork == (offered ? song : nil))
    }

    @Test(arguments: [
        (ImportFailure.songInTheTrash, false), (.songGone("First", now: nil), false),
        (.libraryGone, true),
    ])
    func aSongThatLeftAsItWasSeparatedAgainIsImportedAnew(
        failure: ImportFailure, stillInTheLibrary: Bool
    ) throws {
        // Arrange: separating a song in the library again
        var queue = ImportQueue()
        queue.add([first]) { _ in "First" }
        let listed = try #require(queue.items.first)
        try queue.importAgain(listed.id)
        let song = try queue.beginRequired()

        // Act: the song, or its library, gone meanwhile
        queue.noteFailed(song.id, because: failure)

        // Assert: imported anew, if at all, unless only its disk is away
        let item = try #require(queue.items.first)
        #expect(item.again == (stillInTheLibrary ? .separateAgain(song: "First") : .importAgain))
    }

    @Test func aSongTheLibraryCameToHaveWhileItWaitedIsLeftAlone() throws {
        // Arrange: listed before the library had it
        var queue = ImportQueue()
        queue.add([first, second]) { _ in nil }

        // Act: its turn, once another window imported it
        let begun = queue.beginNext { $0 == first ? "First" : nil }

        // Assert: left alone, as one the library has when added; the next begun
        #expect(queue.items.first?.status == .alreadyInLibrary(as: "First"))
        #expect(queue.items.first?.again == .separateAgain(song: "First"))
        #expect(begun?.file == second)
    }

    @Test func aSongWhoseModelStoppedBeingReadyWaitsAgainFromTheStart() throws {
        // Arrange: come as far as separating
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        queue.reach(.separating(0), for: song.id)

        // Act: the model was deleted as it waited its turn
        queue.noteModelNotReady(song.id)

        // Assert
        #expect(queue.items.first?.status == .waiting)
        #expect(queue.next?.id == song.id)
    }

    @Test func aSongStoppingWhoseModelStoppedBeingReadyIsStopped() throws {
        // Arrange: Stop pressed
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        try queue.askToStop(song.id)

        // Act
        queue.noteModelNotReady(song.id)

        // Assert
        #expect(queue.items.first?.status == .stopped)
    }

    @Test func aSongWaitingOrImportingKeepsTheQueueBusy() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let waiting = queue.isBusy
        let song = try queue.beginRequired()
        let importing = queue.isBusy

        // Act
        queue.noteImported(song.id, as: "First")

        // Assert
        #expect(waiting)
        #expect(importing)
        #expect(!queue.isBusy)
    }
}

extension ImportQueue {
    /// Begins the song next in line, which the test needs there to be:
    /// every queue suite's.
    mutating func beginRequired() throws -> Item {
        let begun = beginNext()
        return try #require(begun)
    }
}
