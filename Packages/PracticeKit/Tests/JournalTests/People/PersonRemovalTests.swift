import Foundation
@_spi(JournalInvariants) import Journal
import Testing

/// Removing a person: hidden at once, then everything of theirs deleted a
/// kind or a range at a time, and the person last; resumed when the
/// journal opens again.
@MainActor
struct PersonRemovalTests {
    /// The models whose rows are a person's own.
    private static let peoplesModels = Set(Journal.schema.entities.map(\.name)).subtracting([
        "Person", "RemovedPerson", "SongRecord", "SectionRecord", "SongChord", "TimelineChord",
        "LyricLine", "SoundDeviceRecord",
    ])

    /// How many rows of each model a person owns the journal holds.
    private static func peoplesRows(in journal: Journal) throws -> [String: Int] {
        try journal.rowCounts().filter { peoplesModels.contains($0.key) }
    }

    @Test func beginningARemovalHidesThePersonAtOnce() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: RowsOfEveryKind.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.beginRemoving(sam)

        // Assert: gone from the people, though not yet from the store
        #expect(try journal.people().map(\.name) == ["Alex"])
        #expect(try journal.rowCounts()["Person"] == 2)
    }

    @Test func theLastPersonLeftCannotBeRemoved() throws {
        // Arrange: Sam being removed
        let journal = try Journal.inMemory(knowing: RowsOfEveryKind.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.lastPerson) { try journal.beginRemoving(alex) }
        #expect(try journal.people().map(\.name) == ["Alex"])
    }

    @Test func aRemovalDeletesEverythingOfThePersonsAndThenThem() async throws {
        // Arrange: Sam and Alex each with a row of every model a person owns
        let journal = try Journal.inMemory(knowing: RowsOfEveryKind.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try RowsOfEveryKind.practice(in: journal, for: sam)
        try RowsOfEveryKind.practice(in: journal, for: alex)
        let before = try journal.rowCounts()

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone are left, every song's record, its sections
        // and chords, the speakers both chose, and the record of Sam's
        // removal, and the journal holds together
        let after = try journal.rowCounts()
        #expect(before.filter { $0.value == 0 }.keys.sorted() == ["RemovedPerson"])
        #expect(
            try Self.peoplesRows(in: journal)
                == before.filter { Self.peoplesModels.contains($0.key) }.mapValues { $0 / 2 })
        #expect(after["SongRecord"] == before["SongRecord"])
        #expect(after["SectionRecord"] == before["SectionRecord"])
        #expect(after["SongChord"] == before["SongChord"])
        #expect(after["TimelineChord"] == before["TimelineChord"])
        #expect(after["LyricLine"] == before["LyricLine"])
        #expect(after["SoundDeviceRecord"] == 1)
        #expect(after["Person"] == 1)
        #expect(after["RemovedPerson"] == 1)
        #expect(try journal.people().map(\.name) == ["Alex"])
        let violations = try journal.invariantViolations()
        #expect(violations == [])
    }

    /// The end state alone: the statement on the person alone takes what
    /// the ranges miss, so this shows a removal ends, all gone, with rows
    /// a clock set wrong dated decades apart, not that the ranges reach
    /// them.
    @Test func rowsDatedLongAgoAndAheadAreGoneOnceTheRemovalEnds() async throws {
        // Arrange: Sam's sessions in 1990 and 2100, a clock set wrong
        let journal = try Journal.inMemory(knowing: RowsOfEveryKind.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        for date in [
            Date(timeIntervalSince1970: 631_152_000), Date(timeIntervalSince1970: 4_102_444_800),
        ] {
            try RowsOfEveryKind.practice(in: journal, for: sam, at: date)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try Self.peoplesRows(in: journal).values.allSatisfy { $0 == 0 })
        #expect(try journal.rowCounts()["Person"] == 1)
    }

    @Test func aRowForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: RowsOfEveryKind.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert: Sam's refused, Alex's kept
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.addGoal(
                .words("Verse"), source: .person, for: sam, on: RowsOfEveryKind.monday)
        }
        try journal.addGoal(.words("Verse"), source: .person, for: alex, on: RowsOfEveryKind.monday)
        #expect(try journal.rowCounts()["Goal"] == 1)
    }

    @Test func aRemovalUnderwayGoesOnWhenTheJournalOpensAgain() async throws {
        // Arrange: Sam's removal begun, and the journal closed before it ran
        let folder = try TemporaryFolder()
        do {
            let journal = try Journal(storage: .folder(folder.journal))
            try journal.know(RowsOfEveryKind.song)
            let sam = try journal.addPerson(named: "Sam", role: .student)
            try journal.addPerson(named: "Alex", role: .student)
            try RowsOfEveryKind.practice(in: journal, for: sam)
            try journal.beginRemoving(sam)
        }
        let reopened = try Journal(storage: .folder(folder.journal))

        // Act
        try await reopened.continueRemoval()

        // Assert
        #expect(try reopened.people().map(\.name) == ["Alex"])
        #expect(try Self.peoplesRows(in: reopened).values.allSatisfy { $0 == 0 })
        #expect(try reopened.rowCounts()["Person"] == 1)
    }
}
