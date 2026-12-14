import Backup
import Foundation
import Testing

/// The name a backup is offered under.
struct BackupNameTests {
    /// Late in the evening of December 14 in California, where Greenwich
    /// is already on the 15th, and early on the 14th in Tokyo.
    @Test(arguments: [
        ("America/Los_Angeles", "2026-12-14T23:30:00-08:00"),
        ("Asia/Tokyo", "2026-12-14T00:30:00+09:00"),
    ])
    func aBackupIsNamedForThePersonsDay(_ zone: String, _ moment: String) throws {
        // Arrange
        let timeZone = try #require(TimeZone(identifier: zone))
        let date = try Date(moment, strategy: .iso8601)

        // Act
        let name = LibraryBackup.suggestedName(at: date, in: timeZone)

        // Assert
        #expect(name == "PracticeKit Backup 2026-12-14.practicekitbackup")
    }
}
