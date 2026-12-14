import Foundation
import Library
import Pipeline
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
        queue.finished(firstItem.id, as: "First")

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
        let info = SongInfo(tempoBPM: 92)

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
        queue.stopped(song.id)

        // Act
        queue.reach(.saving, for: song.id)
        queue.noteFound(SongInfo(tempoBPM: 92), for: song.id)
        queue.noteSaved(.drums, for: song.id)
        queue.finished(song.id, as: "First")
        queue.failed(song.id, .unexpected)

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
        queue.finished(song.id, as: "First")

        // Assert
        #expect(queue.items.first?.status == .waiting)
    }

    @Test func whatWasFoundStaysWithTheSongImported() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        let info = SongInfo(tempoBPM: 92)
        queue.noteFound(info, for: song.id)

        // Act
        queue.finished(song.id, as: "First")

        // Assert
        #expect(queue.items.first?.status == .imported(as: "First", found: info))
    }

    @Test func importingAgainBeginsFromNothingFound() throws {
        // Arrange: found and saved once, then stopped
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        queue.noteFound(SongInfo(tempoBPM: 92), for: song.id)
        queue.noteSaved(.drums, for: song.id)
        queue.stopped(song.id)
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
        queue.failed(song.id, .diskFull)

        // Assert
        #expect(queue.items.first?.status == .failed(.diskFull))
    }

    @Test(arguments: [
        (SongImporter.Failure.unreadable as any Error, ImportFailure.unreadable),
        (StemSeparator.Failure.emptyAudio, .silent),
        (StemSeparator.Failure.modelUnavailable, .modelUnavailable),
        (SeparationModel.Failure.couldNotStart, .separatorCouldNotStart),
        (SongImporter.Failure.missing, .missing),
        (StemSeparator.Failure.separationFailed, .unexpected),
        (CocoaError(.fileWriteOutOfSpace), .diskFull), (POSIXError(.ENOSPC), .diskFull),
    ])
    func anImportsErrorSaysWhyItFailed(error: any Error, failure: ImportFailure) {
        // Act & Assert
        #expect(ImportFailure(error) == failure)
    }

    @Test func aSongWaitingOrImportingKeepsTheQueueBusy() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let waiting = queue.isBusy
        let song = try queue.beginRequired()
        let importing = queue.isBusy

        // Act
        queue.finished(song.id, as: "First")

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
