import Foundation
import Library
import Pipeline
import Separation
import Testing

struct ImportFailureTests {
    private let file = URL(fileURLWithPath: "/Music/Harbor Road.m4a")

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

    @Test(arguments: [
        ImportFailure.missing, .diskFull, .modelUnavailable, .separatorCouldNotStart, .unexpected,
    ])
    func aSongInTheLibraryIsToldToSeparateAgain(failure: ImportFailure) throws {
        // Arrange: a song the library has, separated again
        var queue = ImportQueue()
        queue.add([file]) { _ in "Harbor Road" }
        let song = try #require(queue.items.first)
        try queue.importAgain(song.id)
        _ = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: failure)

        // Assert
        let failed = try #require(queue.items.first)
        let sentence = failure.explanation(naming: failed.again)
        #expect(failed.again == .separateAgain(song: "Harbor Road"))
        #expect(sentence.contains("Separate Again"))
        #expect(!sentence.contains("Import Again"))
    }

    @Test(arguments: [
        ImportFailure.missing, .diskFull, .modelUnavailable, .separatorCouldNotStart, .unexpected,
    ])
    func aSongNotInTheLibraryIsToldToImportAgain(failure: ImportFailure) throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([file]) { _ in nil }
        let song = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: failure)

        // Assert
        let failed = try #require(queue.items.first)
        #expect(failed.again == .importAgain)
        #expect(failure.explanation(naming: failed.again).contains("Import Again"))
    }

    @Test func voiceOverSaysASongInTheLibraryCouldntBeSeparatedAgain() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([file]) { _ in "Harbor Road" }
        let song = try #require(queue.items.first)
        try queue.importAgain(song.id)
        _ = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: .diskFull)

        // Assert
        let failed = try #require(queue.items.first)
        #expect(
            failed.announcement(of: .diskFull)
                == "Harbor Road couldn't be separated again. There isn't enough free space on the disk for this song. Make room, then choose Separate Again."
        )
    }

    @Test func voiceOverSaysASongNotInTheLibraryCouldntBeImported() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([file]) { _ in nil }
        let song = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: .diskFull)

        // Assert
        let failed = try #require(queue.items.first)
        #expect(
            failed.announcement(of: .diskFull)
                == "Harbor Road couldn't be imported. There isn't enough free space on the disk for this song. Make room, then choose Import Again."
        )
    }
}
