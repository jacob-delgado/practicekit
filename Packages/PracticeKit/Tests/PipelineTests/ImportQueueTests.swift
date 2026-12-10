import Foundation
import Pipeline
import Testing

struct ImportQueueTests {
    private let first = URL(fileURLWithPath: "/Music/First.m4a")
    private let second = URL(fileURLWithPath: "/Music/Second.m4a")

    @Test func songsAreImportedInTheOrderTheyWereAdded() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { _ in false }
        let firstItem = try #require(queue.next)

        // Act
        queue.update(firstItem.id, to: .imported)

        // Assert
        #expect(firstItem.file == first)
        #expect(queue.next?.file == second)
    }

    @Test func nothingElseStartsWhileASongIsImporting() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first, second]) { _ in false }
        let importing = try #require(queue.next)

        // Act
        queue.update(importing.id, to: .importing(.reading))

        // Assert
        #expect(queue.next == nil)
    }

    @Test func aSongTheLibraryHasIsSkipped() {
        // Arrange
        var queue = ImportQueue()

        // Act
        queue.add([first, second]) { $0 == first }

        // Assert
        #expect(queue.items.map(\.status) == [.alreadyInLibrary, .waiting])
        #expect(queue.next?.file == second)
    }

    @Test func aSongAlreadyInLineIsNotAddedTwice() {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in false }

        // Act
        queue.add([first, second]) { _ in false }

        // Assert
        #expect(queue.items.map(\.file) == [first, second])
    }

    @Test func importAgainPutsASettledSongBackInLine() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in true }
        let skipped = try #require(queue.items.first)

        // Act
        queue.importAgain(skipped.id)

        // Assert
        #expect(queue.next?.id == skipped.id)
    }

    @Test(arguments: [
        (ImportQueue.Status.imported, true), (.alreadyInLibrary, true), (.waiting, false),
        (.importing(.separating(0.5)), false), (.stopped, false), (.failed("Unreadable"), false),
    ])
    func onlyASongInTheLibraryIsReplacedByImportingItAgain(
        status: ImportQueue.Status, isInLibrary: Bool
    ) {
        // Act & Assert
        #expect(status.isInLibrary == isInLibrary)
    }

    @Test func importAgainLeavesAWaitingSongAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in false }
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
        queue.add([first, second]) { $0 == first }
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
