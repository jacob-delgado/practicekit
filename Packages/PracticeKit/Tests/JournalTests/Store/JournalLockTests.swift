import Foundation
import Journal
import Testing

/// The lock one run of the app holds beside its journal, so a second copy
/// of PracticeKit never opens the same journal.
struct JournalLockTests {
    @Test func aSecondTakeIsRefusedWhileTheFirstHoldsIt() throws {
        // Arrange
        let folder = try Self.folder()
        defer { Self.remove(folder) }
        let first = try JournalLock.take(in: folder)

        // Act & Assert
        #expect(throws: JournalLock.Failure.heldElsewhere) { try JournalLock.take(in: folder) }
        withExtendedLifetime(first) {}
    }

    @Test func theLockIsFreeOnceItsHolderGoes() throws {
        // Arrange: held, then let go as its holder goes
        let folder = try Self.folder()
        defer { Self.remove(folder) }
        try Self.holdAndLetGo(in: folder)

        // Act & Assert
        #expect(throws: Never.self) { try JournalLock.take(in: folder) }
    }

    @Test func itsFolderIsMadeIfNeedBe() throws {
        // Arrange
        let parent = try Self.folder()
        defer { Self.remove(parent) }
        let folder = parent.appending(path: "Not Yet", directoryHint: .isDirectory)

        // Act
        let lock = try JournalLock.take(in: folder)

        // Assert
        #expect(lock.file == folder.appending(path: "journal.lock"))
        #expect(FileManager.default.fileExists(atPath: lock.file.path(percentEncoded: false)))
    }

    @Test func aFolderThatCantBeMadeIsSaid() throws {
        // Arrange: a file stands where the folder would go
        let parent = try Self.folder()
        defer { Self.remove(parent) }
        let inTheWay = parent.appending(path: "In the Way")
        try Data().write(to: inTheWay)

        // Act & Assert
        #expect(throws: JournalLock.Failure.couldNotMake) { try JournalLock.take(in: inTheWay) }
    }

    private static func holdAndLetGo(in folder: URL) throws {
        let held = try JournalLock.take(in: folder)
        withExtendedLifetime(held) {}
    }

    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "JournalLockTests \(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func remove(_ folder: URL) {
        do {
            try FileManager.default.removeItem(at: folder)
        } catch {
            Issue.record(error, "the test's folder stays behind")
        }
    }
}
