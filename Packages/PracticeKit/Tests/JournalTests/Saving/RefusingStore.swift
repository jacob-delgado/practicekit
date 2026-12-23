import Foundation
@_spi(JournalInvariants) import Journal
import Testing

/// A store that refuses the journal's saves as invalid while it
/// ``refuses``: the one failed save the journal undoes and carries on
/// after, as a write rolled back.
@MainActor
final class RefusingStore {
    /// A change the store refuses as invalid: a required value missing
    /// (Core Data's `NSValidationMissingMandatoryPropertyError`).
    static let invalid = NSError(domain: NSCocoaErrorDomain, code: 1_570)

    /// Whether it refuses each save.
    var refuses = false

    /// Throws ``invalid`` while it refuses: a journal's `beforeSaving`.
    func save() throws {
        if refuses { throw Self.invalid }
    }

    /// A journal kept in memory whose saves this store makes, checking
    /// the walking rules after each, as `Journal.inMemory(knowing:)`.
    func journal() throws -> Journal {
        try Journal.inMemory { try self.save() }
    }

    /// Makes `write` with its save refused, and expects it undone
    /// (``Journal/Failure/notSaved``).
    func refusing(
        _ write: () throws -> Void, sourceLocation: SourceLocation = #_sourceLocation
    ) {
        refuses = true
        defer { refuses = false }
        #expect(throws: Journal.Failure.notSaved, sourceLocation: sourceLocation) {
            try write()
        }
    }
}
