import Journal
import SwiftData
import Testing

/// A save that fails, as on a full disk or a drive taken away, leaves the
/// journal as it was, so trying the write again makes it once.
@MainActor
struct JournalSaveFailureTests {
    private struct DiskFull: Error {}

    /// A disk that can fill up: saves fail while it is full.
    private final class Disk {
        var isFull = false
    }

    private static func journal(on disk: Disk) throws -> Journal {
        try Journal(url: nil) { context in
            if disk.isFull { throw DiskFull() }
            try context.save()
        }
    }

    @Test func aWriteThatFailedToSaveIsNotShown() throws {
        // Arrange
        let disk = Disk()
        let journal = try Self.journal(on: disk)
        try journal.addPerson(named: "Ana", role: .student)
        disk.isFull = true

        // Act
        #expect(throws: DiskFull.self) { try journal.addPerson(named: "Ben", role: .student) }

        // Assert
        #expect(try journal.people().map(\.name) == ["Ana"])
    }

    @Test func aWriteTriedAgainAfterAFailedSaveIsMadeOnce() throws {
        // Arrange: adding Ben failed, then the disk had room again
        let disk = Disk()
        let journal = try Self.journal(on: disk)
        try journal.addPerson(named: "Ana", role: .student)
        disk.isFull = true
        #expect(throws: DiskFull.self) { try journal.addPerson(named: "Ben", role: .student) }
        disk.isFull = false

        // Act
        try journal.addPerson(named: "Ben", role: .student)

        // Assert
        #expect(try journal.people().map(\.name) == ["Ana", "Ben"])
    }

    @Test func aChangeThatFailedToSaveIsUndone() throws {
        // Arrange
        let disk = Disk()
        let journal = try Self.journal(on: disk)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        disk.isFull = true

        // Act
        ana.name = "Anna"
        #expect(throws: DiskFull.self) { try journal.save() }

        // Assert
        #expect(ana.name == "Ana")
    }
}
