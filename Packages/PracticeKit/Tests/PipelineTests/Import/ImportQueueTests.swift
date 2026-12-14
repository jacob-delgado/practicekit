import Foundation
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
        let firstItem = try #require(queue.next)

        // Act
        queue.update(firstItem.id, to: .imported(as: "First"))

        // Assert
        #expect(firstItem.file == first)
        #expect(queue.next?.file == second)
    }

    @Test func nothingElseStartsWhileASongIsImporting() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { _ in nil }
        let importing = try #require(queue.next)

        // Act
        queue.update(importing.id, to: .importing(.reading))

        // Assert
        #expect(queue.next == nil)
    }

    @Test func aSongTheLibraryHasIsSkippedAndNamed() {
        // Arrange
        var queue = ImportQueue()

        // Act: the library has First as "First 2", beside another First
        queue.add([first, second]) { $0 == first ? "First 2" : nil }

        // Assert
        #expect(queue.items.map(\.status) == [.alreadyInLibrary(as: "First 2"), .waiting])
        #expect(queue.items.map(\.status.songInLibrary) == ["First 2", nil])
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

    @Test func importAgainPutsASettledSongBackInLine() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in "First" }
        let skipped = try #require(queue.items.first)

        // Act
        queue.importAgain(skipped.id)

        // Assert
        #expect(queue.next?.id == skipped.id)
    }

    @Test(arguments: [
        (ImportQueue.Status.imported(as: "First 2"), String?("First 2")),
        (.alreadyInLibrary(as: "First"), "First"), (.waiting, nil),
        (.importing(.separating(0.5)), nil), (.stopped, nil), (.failed(.unreadable), nil),
    ])
    func onlyASongInTheLibraryIsReplacedByImportingItAgain(
        status: ImportQueue.Status, song: String?
    ) {
        // Act & Assert
        #expect(status.songInLibrary == song)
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

    @Test func importAgainLeavesAFailureItCannotHelpAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try #require(queue.next)
        queue.update(item.id, to: .failed(.silent))

        // Act
        queue.importAgain(item.id)

        // Assert
        #expect(queue.items.first?.status == .failed(.silent))
        #expect(queue.next == nil)
    }

    @Test func importAgainLeavesASongJustImportedAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try #require(queue.next)
        queue.update(item.id, to: .imported(as: "First"))

        // Act: the same file would make the same tracks
        queue.importAgain(item.id)

        // Assert
        #expect(queue.items.first?.status == .imported(as: "First"))
    }

    @Test func importAgainRetriesAFailureItCanHelp() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try #require(queue.next)
        queue.update(item.id, to: .failed(.modelUnavailable))

        // Act
        queue.importAgain(item.id)

        // Assert
        #expect(queue.next?.id == item.id)
    }

    @Test(arguments: [
        (ImportQueue.Status.alreadyInLibrary(as: "First"), true), (.stopped, true),
        (.imported(as: "First"), false),
        (.failed(.modelUnavailable), true), (.failed(.unexpected), true),
        (.failed(.missing), true), (.failed(.diskFull), true),
        (.failed(.notAudio), false), (.failed(.unreadable), false), (.failed(.silent), false),
        (.waiting, false), (.importing(.saving), false),
    ])
    func importAgainIsOfferedOnlyWhereItCanHelp(status: ImportQueue.Status, offered: Bool) {
        // Act & Assert
        #expect(status.canImportAgain == offered)
    }

    @Test(arguments: [
        (SongImporter.Failure.unreadable as any Error, ImportFailure.unreadable),
        (StemSeparator.Failure.emptyAudio, .silent),
        (StemSeparator.Failure.modelUnavailable, .modelUnavailable),
        (SongImporter.Failure.missing, .missing),
        (StemSeparator.Failure.separationFailed, .unexpected),
        (CocoaError(.fileWriteOutOfSpace), .diskFull), (POSIXError(.ENOSPC), .diskFull),
    ])
    func anImportsErrorSaysWhyItFailed(error: any Error, failure: ImportFailure) {
        // Act & Assert
        #expect(ImportFailure(error) == failure)
    }

    @Test func importAgainLeavesAWaitingSongAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try #require(queue.next)
        queue.update(item.id, to: .importing(.analyzing))

        // Act
        queue.importAgain(item.id)

        // Assert
        #expect(queue.items.first?.status == .importing(.analyzing))
    }

    @Test func removingAndClearingTakeSongsOut() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { $0 == first ? "First" : nil }
        let waiting = try #require(queue.next)

        // Act: clear the skipped song, then remove the waiting one
        queue.clearSettled()
        let afterClear = queue.items.map(\.file)
        queue.remove(waiting.id)

        // Assert
        #expect(afterClear == [second])
        #expect(queue.items.isEmpty)
    }
}
