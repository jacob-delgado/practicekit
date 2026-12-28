import Foundation
import PracticeVocabulary
import SwiftData

/// Someone removed from the people: hidden from the moment the removal
/// begins, and kept after it ends. While a ``Person`` with its ID is still
/// there, the removal hasn't finished, and the next open carries it on.
/// Once it ends, this is the one place the journal keeps who they were,
/// for the sweep of their takes' files.
@Model
final class RemovedPerson {
    /// The person's identity, one row each: a removal begun again writes
    /// none (``Journal/beginRemoving(_:at:)``).
    var id = UUID()
    /// Their name as their removal began, to say whose takes couldn't be
    /// deleted; nil once the sweep has deleted every take of theirs
    /// (``Journal/forgetName(ofRemoved:)``).
    var name: String?
    /// When their removal began.
    var removedAt = Date.now

    /// `person`, removed at `date`.
    init(_ person: Person, removedAt date: Date) {
        id = person.id
        name = person.name
        removedAt = date
    }

    /// The record, as a value.
    var facts: RemovedPersonFacts {
        RemovedPersonFacts(id: id, name: name, removedAt: removedAt)
    }
}
