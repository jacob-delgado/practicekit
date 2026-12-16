import Foundation
import Journal
import SwiftData
import Testing

/// The store's change history, which SwiftData keeps on its own and
/// nothing reads: trimmed to its last week as the journal opens, so it
/// never outgrows what the journal holds.
@MainActor
struct HistoryTrimTests {
    @Test func historyMoreThanAWeekOldGoesAsTheJournalOpens() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        let before = try Self.transactions(in: folder)

        // Act
        _ = try Journal(storage: .folder(folder.journal), now: .now + 8 * 86_400)

        // Assert
        #expect(before > 0)
        #expect(try Self.transactions(in: folder) == 0)
    }

    @Test func historyOfTheLastWeekStays() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try folder.keepJournal(holding: "Sam")
        let kept = try Self.transactions(in: folder)

        // Act
        _ = try Journal(storage: .folder(folder.journal), now: .now + 6 * 86_400)

        // Assert
        #expect(try Self.transactions(in: folder) == kept)
    }

    /// How many transactions the store's history holds, read without the
    /// journal.
    private static func transactions(in folder: TemporaryFolder) throws -> Int {
        let configuration = ModelConfiguration(
            schema: Journal.schema, url: folder.file("journal.store"), allowsSave: false,
            cloudKitDatabase: .none)
        let container = try ModelContainer(for: Journal.schema, configurations: configuration)
        return try ModelContext(container)
            .fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).count
    }
}
