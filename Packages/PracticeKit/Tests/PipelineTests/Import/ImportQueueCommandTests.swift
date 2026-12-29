import Foundation
import Pipeline
import PracticeVocabulary
import Testing

/// The person's commands on the import queue: Stop, Don't Import and
/// Remove from List, Import Again and Clear Finished; Save Artwork Again's
/// are in ``ArtworkAgainQueueTests``.
struct ImportQueueCommandTests {
    private let first = URL(fileURLWithPath: "/Music/First.m4a")
    private let second = URL(fileURLWithPath: "/Music/Second.m4a")

    @Test func stopAsksTheSongImportingToStop() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        queue.reach(.analyzing, for: song.id)

        // Act
        try queue.askToStop(song.id)

        // Assert
        #expect(queue.items.first?.status == .stopping(.init(stage: .analyzing)))
        #expect(queue.items.first?.status.isSettled == false)
    }

    @Test(arguments: [
        ImportQueue.Status.waiting, .stopping(.init()), .imported(as: "First", found: nil),
        .alreadyInLibrary(as: "First"), .stopped, .failed(.unexpected),
    ])
    func stopIsRefusedForASongNotImporting(status: ImportQueue.Status) {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])
        let song = queue.items[0]

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.notImporting) { try queue.askToStop(song.id) }
        #expect(queue.items.first?.status == status)
    }

    @Test func stopIsRefusedWhileTheSongIsSaved() {
        // Arrange: saving can't be stopped partway
        let saving = ImportQueue.Status.importing(.init(stage: .saving))
        var queue = ImportQueue(showing: [.init(file: first, status: saving)])
        let song = queue.items[0]

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.saving) { try queue.askToStop(song.id) }
        #expect(queue.items.first?.status == saving)
    }

    @Test(arguments: [
        (ImportQueue.Status.importing(.init(stage: .reading)), true),
        (.importing(.init(stage: .analyzing)), true),
        (.importing(.init(stage: .separating(0.5))), true),
        (.importing(.init(stage: .saving)), false), (.stopping(.init()), false),
        (.waiting, false), (.imported(as: "First", found: nil), false), (.stopped, false),
    ])
    func stopIsOfferedOnlyWhereItCanStop(status: ImportQueue.Status, offered: Bool) {
        // Act & Assert
        #expect(status.canStop == offered)
    }

    @Test func aSongThatFinishesAfterStopIsImported() throws {
        // Arrange: Stop came too late to stop it
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        try queue.askToStop(song.id)

        // Act
        queue.noteImported(song.id, as: "First")

        // Assert
        #expect(queue.items.first?.status == .imported(as: "First", found: nil))
    }

    @Test func aSongStoppingEndsStopped() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let song = try queue.beginRequired()
        try queue.askToStop(song.id)

        // Act
        queue.noteStopped(song.id)

        // Assert
        #expect(queue.items.first?.status == .stopped)
    }

    @Test(arguments: [ImportQueue.Status.importing(.init()), .stopping(.init())])
    func theSongImportingCantBeLeftOut(status: ImportQueue.Status) {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])
        let song = queue.items[0]

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.importing) { try queue.leaveOut(song.id) }
        #expect(queue.items.count == 1)
    }

    @Test(arguments: [
        ImportQueue.Status.waiting, .imported(as: "First", found: nil),
        .alreadyInLibrary(as: "First"), .stopped, .failed(.notAudio),
    ])
    func aSongWaitingOrFinishedWithCanBeLeftOut(status: ImportQueue.Status) throws {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])
        let song = queue.items[0]

        // Act
        try queue.leaveOut(song.id)

        // Assert
        #expect(queue.items.isEmpty)
    }

    @Test func aCommandForASongNotListedIsRefused() {
        // Arrange
        var queue = ImportQueue()
        let gone = UUID()

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.noSuchSong) { try queue.askToStop(gone) }
        #expect(throws: ImportQueue.Refusal.noSuchSong) { try queue.leaveOut(gone) }
        #expect(throws: ImportQueue.Refusal.noSuchSong) { try queue.importAgain(gone) }
    }

    @Test func importAgainPutsASettledSongBackInLine() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in "First" }
        let skipped = try #require(queue.items.first)

        // Act
        try queue.importAgain(skipped.id)

        // Assert
        #expect(queue.next?.id == skipped.id)
    }

    @Test(arguments: [
        (ImportQueue.Status.imported(as: "First 2", found: nil), String?("First 2")),
        (.alreadyInLibrary(as: "First"), "First"), (.waiting, nil),
        (.importing(.init(stage: .separating(0.5))), nil), (.stopping(.init()), nil),
        (.stopped, nil), (.failed(.unreadable), nil),
    ])
    func onlyASongInTheLibraryIsReplacedByImportingItAgain(
        status: ImportQueue.Status, song: String?
    ) {
        // Act & Assert
        #expect(ImportQueue.Item(file: first, status: status).songInLibrary == song)
    }

    @Test func aSongSeparatedAgainAndStoppedIsStillInTheLibrary() throws {
        // Arrange: in the library, separating again
        var queue = ImportQueue()
        queue.add([first]) { _ in "First" }
        let song = queue.items[0]
        try queue.importAgain(song.id)
        _ = try queue.beginRequired()

        // Act
        queue.noteStopped(song.id)

        // Assert: Separate Again asks about it again
        #expect(queue.items.first?.songInLibrary == "First")
    }

    @Test func aSongSeparatedAgainThatFailedIsStillInTheLibrary() throws {
        // Arrange: in the library, separating again
        var queue = ImportQueue()
        queue.add([first]) { _ in "First" }
        let song = queue.items[0]
        try queue.importAgain(song.id)
        _ = try queue.beginRequired()

        // Act
        queue.noteFailed(song.id, because: .unexpected)

        // Assert
        #expect(queue.items.first?.songInLibrary == "First")
    }

    @Test func importAgainLeavesAFailureItCannotHelpAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try queue.beginRequired()
        queue.noteFailed(item.id, because: .silent)

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) { try queue.importAgain(item.id) }
        #expect(queue.items.first?.status == .failed(.silent))
        #expect(queue.next == nil)
    }

    @Test func importAgainLeavesASongJustImportedAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try queue.beginRequired()
        queue.noteImported(item.id, as: "First")

        // Act & Assert: the same file would make the same tracks
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) { try queue.importAgain(item.id) }
        #expect(queue.items.first?.status == .imported(as: "First", found: nil))
    }

    /// A song just imported whose tracks can't be read is separated
    /// again from its own file, the song it is in the library kept.
    @Test(arguments: [
        ImportQueue.Status.imported(as: "First", found: nil),
        .partlyImported(
            as: "First",
            without: .artwork(of: SongID(), because: .unwritable, tried: .withTheTracks), found: nil
        ),
    ])
    func separateAgainPutsASongImportedHereBackInLine(status: ImportQueue.Status) throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try queue.beginRequired()
        switch status {
        case .partlyImported(let song, let unsaved, _):
            queue.notePartlyImported(item.id, as: song, without: unsaved)
        default: queue.noteImported(item.id, as: "First")
        }

        // Act
        try queue.separateAgain(item.id)

        // Assert
        #expect(queue.next?.id == item.id)
        #expect(queue.items.first?.again == .separateAgain(song: "First"))
    }

    /// Only a song imported here is separated again from the note on its
    /// tracks: any other has Import Again, or nothing to make again.
    @Test(arguments: [
        ImportQueue.Status.waiting, .importing(.init()), .stopping(.init()),
        .alreadyInLibrary(as: "First"), .stopped, .failed(.unexpected),
    ])
    func separateAgainIsRefusedForASongNotImportedHere(status: ImportQueue.Status) {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])
        let item = queue.items[0]

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) { try queue.separateAgain(item.id) }
        #expect(queue.items.first?.status == status)
    }

    @Test func importAgainRetriesAFailureItCanHelp() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try queue.beginRequired()
        queue.noteFailed(item.id, because: .modelUnavailable)

        // Act
        try queue.importAgain(item.id)

        // Assert
        #expect(queue.next?.id == item.id)
    }

    @Test func importAgainLeavesASongImportingAlone() throws {
        // Arrange
        var queue = ImportQueue()
        queue.add([first]) { _ in nil }
        let item = try queue.beginRequired()
        queue.reach(.analyzing, for: item.id)

        // Act & Assert
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) { try queue.importAgain(item.id) }
        #expect(queue.items.first?.status == .importing(.init(stage: .analyzing)))
    }

    @Test(arguments: [
        (ImportQueue.Status.alreadyInLibrary(as: "First"), true), (.stopped, true),
        (.imported(as: "First", found: nil), false),
        (.failed(.modelUnavailable), true), (.failed(.unexpected), true),
        (.failed(.missing), true), (.failed(.diskFull), true),
        (.failed(.notAudio), false), (.failed(.unreadable), false), (.failed(.silent), false),
        (.waiting, false), (.importing(.init(stage: .saving)), false), (.stopping(.init()), false),
    ])
    func importAgainIsOfferedOnlyWhereItCanHelp(status: ImportQueue.Status, offered: Bool) {
        // Act & Assert
        #expect(status.canImportAgain == offered)
    }

    @Test func clearingTakesOutEverySongFinishedWith() throws {
        // Arrange: one skipped, one imported, one importing, one waiting
        var queue = ImportQueue()
        let third = URL(fileURLWithPath: "/Music/Third.m4a")
        let fourth = URL(fileURLWithPath: "/Music/Fourth.m4a")
        queue.add([first, second, third, fourth]) { $0 == first ? "First" : nil }
        let imported = try queue.beginRequired()
        queue.noteImported(imported.id, as: "Second")
        _ = try queue.beginRequired()

        // Act
        queue.clearFinished()

        // Assert
        #expect(queue.items.map(\.file) == [third, fourth])
    }

    @Test(arguments: [
        ImportQueue.Status.stopped, .failed(.unexpected), .failed(.missing),
        .failed(.diskFull), .failed(.modelUnavailable),
    ])
    func clearingKeepsASongThatCanStillBeImported(status: ImportQueue.Status) {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])

        // Act
        queue.clearFinished()

        // Assert: its Import Again stays
        #expect(queue.items.map(\.status) == [status])
    }

    @Test(arguments: [
        ImportQueue.Status.imported(as: "First", found: nil), .alreadyInLibrary(as: "First"),
        .failed(.notAudio), .failed(.unreadable), .failed(.silent),
    ])
    func clearingTakesOutASongFinishedWith(status: ImportQueue.Status) {
        // Arrange
        var queue = ImportQueue(showing: [.init(file: first, status: status)])

        // Act
        queue.clearFinished()

        // Assert
        #expect(queue.items.isEmpty)
    }
}
