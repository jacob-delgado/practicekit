import Foundation
@_spi(JournalInvariants) import Journal
import SwiftData
import Testing

/// A write saves all it changed or nothing. A save the store refuses as
/// invalid is undone and the journal carries on; any other failed save,
/// as on a full disk, closes the journal, which then refuses every write
/// until it is opened afresh.
@MainActor
struct JournalSaveFailureTests {
    private struct DiskFull: Error {}

    /// The store's saves: each fails with `failure` while there is one.
    private final class Store {
        var failure: (any Error)?
    }

    /// Whoever holds the journal: how many times it heard it close.
    private final class Holder {
        var heardClosed = 0
    }

    /// A change the store refuses as invalid: a required value or link
    /// missing (Core Data's `NSValidationMissingMandatoryPropertyError`).
    nonisolated private static let invalid = NSError(domain: NSCocoaErrorDomain, code: 1570)

    private static func journal(on store: Store) throws -> Journal {
        try Journal.inMemory {
            if let failure = store.failure { throw failure }
        }
    }

    @Test func aWriteThatFailedToSaveIsNotShown() throws {
        // Arrange
        let store = Store()
        let journal = try Self.journal(on: store)
        try journal.addPerson(named: "Ana", role: .student)
        store.failure = DiskFull()

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.addPerson(named: "Ben", role: .student)
        }

        // Assert
        #expect(try journal.people().map(\.name) == ["Ana"])
    }

    @Test func aJournalThatFailedToSaveRefusesEveryWriteAfter() throws {
        // Arrange: adding Ben failed, then the disk had room again
        let store = Store()
        let journal = try Self.journal(on: store)
        try journal.addPerson(named: "Ana", role: .student)
        store.failure = DiskFull()
        #expect(throws: Journal.Failure.closed) {
            try journal.addPerson(named: "Ben", role: .student)
        }
        store.failure = nil

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.addPerson(named: "Cy", role: .student)
        }

        // Assert
        #expect(try journal.people().map(\.name) == ["Ana"])
    }

    @Test func aChangeThatFailedToSaveIsUndone() throws {
        // Arrange
        let store = Store()
        let journal = try Self.journal(on: store)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        store.failure = DiskFull()

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.update(ana, name: "Anna", role: .teacher)
        }

        // Assert
        #expect(ana.name == "Ana")
        #expect(ana.role == .student)
    }

    /// How the store refuses a save as invalid: Core Data's code for a
    /// required value or link found empty as the save checks each row,
    /// and SwiftData's error for a delete that leaves another row's
    /// required link empty. Injected, as no write the journal makes
    /// leaves a required link empty: every list a required link backs
    /// cascades, so a delete takes its rows with it.
    /// `SwiftDataRollbackTests` has the store throw SwiftData's.
    nonisolated private static let refusals: [any Error] = [
        invalid, SwiftDataError.modelValidationFailure,
    ]

    @Test(arguments: refusals)
    func aChangeRefusedAsInvalidIsUndoneAndTheJournalCarriesOn(refusal: any Error) throws {
        // Arrange: adding Ben was refused as invalid
        let store = Store()
        let journal = try Self.journal(on: store)
        try journal.addPerson(named: "Ana", role: .student)
        store.failure = refusal
        #expect(throws: Journal.Failure.notSaved) {
            try journal.addPerson(named: "Ben", role: .student)
        }
        store.failure = nil

        // Act
        try journal.addPerson(named: "Cy", role: .student)

        // Assert: Cy saved on his own, nothing of Ben with him
        #expect(try journal.people().map(\.name) == ["Ana", "Cy"])
    }

    @Test func aWriteTheJournalRefusesLeavesItOpen() throws {
        // Arrange: removing the only person was refused
        let store = Store()
        let journal = try Self.journal(on: store)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        #expect(throws: Journal.Failure.lastPerson) { try journal.beginRemoving(ana) }

        // Act
        try journal.addPerson(named: "Ben", role: .student)

        // Assert
        #expect(try journal.people().map(\.name) == ["Ana", "Ben"])
    }

    @Test func aWriteThatThrowsPartWayKeepsNoneOfItsRows() throws {
        // Arrange: Sam being removed, so his session is refused once its
        // rows are in
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.startSession(
                for: sam, song: nil, steps: [(.warmUp, 5), (.scale, 10)], at: .now)
        }

        // Act
        try journal.addGoal(.words("Verse"), source: .person, for: alex, on: .now)

        // Assert: the session and its steps went with the refusal; the
        // goal was saved alone
        let rows = try journal.rowCounts()
        #expect(rows["PracticeSession"] == 0)
        #expect(rows["SessionStep"] == 0)
        #expect(rows["Goal"] == 1)
    }

    @Test func whoeverHoldsTheJournalHearsItClosedOnceTheWriteIsOver() async throws {
        // Arrange
        let store = Store()
        let journal = try Self.journal(on: store)
        let holder = Holder()
        journal.onClose = { holder.heardClosed += 1 }
        store.failure = DiskFull()

        // Act
        #expect(throws: Journal.Failure.closed) {
            try journal.addPerson(named: "Ana", role: .student)
        }
        let heardDuringTheWrite = holder.heardClosed
        for _ in 0..<10 where holder.heardClosed == 0 { await Task.yield() }
        #expect(throws: Journal.Failure.closed) {
            try journal.addPerson(named: "Ben", role: .student)
        }
        for _ in 0..<10 { await Task.yield() }

        // Assert: not while the write that failed was still on, and once
        #expect(heardDuringTheWrite == 0)
        #expect(holder.heardClosed == 1)
    }
}
