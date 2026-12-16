import Foundation
import SwiftData

/// A row's to-one link to a parent that keeps no list of its rows: the
/// rows are found from the parent only by a predicate on the row, through
/// the link's own index (`docs/data-model.md`, *One way*).
struct OneWayLink {
    /// What a row is to the parent it links to.
    enum Role {
        /// A record of what happened: a parent such a row names is
        /// retired, never deleted, but for a person removed.
        case history
        /// Someone's current choice about the parent: deleted with it.
        case choice
    }

    /// How a removal deletes a person's rows of one kind: a range at a time
    /// where one statement for all of them would hold the main actor too
    /// long, and then always one statement for whatever is left.
    enum Split<Row> {
        /// One statement for them all.
        case whole
        /// A quarter at a time, by the time each row holds.
        case quarters(KeyPath<Row, Date> & Sendable)
        /// A year at a time, by the time each row holds.
        case years(KeyPath<Row, Date> & Sendable)
        /// A year at a time, by the day each row holds, as a
        /// ``DayNumber``'s raw value.
        case yearsOfDays(KeyPath<Row, Int> & Sendable)
        /// Fifty at a time, found by their identifiers first.
        case fifties
    }

    /// The row's model, its link and the parent's model, as the shape
    /// listing names them.
    let model: String
    let link: String
    let parent: String
    let role: Role
    /// Deletes the rows of the parent given, a statement at a time, each
    /// saved on its own; false when it stopped as its task was cancelled.
    let removeRows: @MainActor (Journal, PersistentIdentifier) async throws -> Bool
    /// Whether any row of the parent given is left.
    let hasRows: @MainActor (Journal, PersistentIdentifier) throws -> Bool

    /// The link `link` from a row to the person whose it is.
    static func person<Row: PersistentModel>(
        _ link: KeyPath<Row, Person> & Sendable, split: Split<Row> = .whole
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: "person", parent: "Person", role: .history,
            removeRows: { journal, person in
                try await journal.removeRows(linkedBy: link, to: person, split: split)
            },
            hasRows: { journal, person in try journal.hasRows(linkedBy: link, to: person) })
    }
}

extension Journal {
    /// Every one-way link, each once. A person's removal deletes their rows
    /// in this order, heaviest first, though any order is right, as no
    /// row of theirs points at another of theirs.
    static let oneWayLinks: [OneWayLink] = [
        .person(\PracticeSession.person, split: .quarters(\.startedAt)),
        .person(\Goal.person, split: .yearsOfDays(\.dayValue)),
        .person(\PlayTime.person, split: .years(\.startedAt)),
        .person(\QuizDay.person, split: .yearsOfDays(\.dayValue)),
        .person(\ChangeDrill.person),
        .person(\LessonDay.person),
        .person(\CardReview.person, split: .fifties),
        .person(\ScaleProgress.person),
        .person(\Setlist.person),
        .person(\SongProgress.person),
        .person(\TheoryLessonDone.person),
        .person(\ReportComment.person),
        .person(\ReportSuggestion.person),
        .person(\TakenBackReplyItem.person),
    ]
}

/// The predicates a one-way link builds from its key path.
enum LinkPredicate {
    /// The rows `link` ties to the person `person`.
    static func rows<Row: PersistentModel>(
        linkedBy link: KeyPath<Row, Person> & Sendable, to person: PersistentIdentifier
    ) -> Predicate<Row> {
        Predicate { row in linked(row, by: link, to: person) }
    }

    /// The rows `link` ties to the person `person` whose `key` is in
    /// `range`.
    static func rows<Row: PersistentModel, Value: Comparable & Codable & Sendable>(
        linkedBy link: KeyPath<Row, Person> & Sendable, to person: PersistentIdentifier,
        whose key: KeyPath<Row, Value> & Sendable, isIn range: Range<Value>
    ) -> Predicate<Row> {
        Predicate { row in
            PredicateExpressions.build_Conjunction(
                lhs: linked(row, by: link, to: person),
                rhs: PredicateExpressions.build_Conjunction(
                    lhs: PredicateExpressions.build_Comparison(
                        lhs: PredicateExpressions.build_KeyPath(root: row, keyPath: key),
                        rhs: PredicateExpressions.build_Arg(range.lowerBound),
                        op: .greaterThanOrEqual),
                    rhs: PredicateExpressions.build_Comparison(
                        lhs: PredicateExpressions.build_KeyPath(root: row, keyPath: key),
                        rhs: PredicateExpressions.build_Arg(range.upperBound), op: .lessThan)))
        }
    }

    /// The rows among `identifiers`.
    static func rows<Row: PersistentModel>(
        among identifiers: [PersistentIdentifier]
    ) -> Predicate<Row> {
        #Predicate<Row> { identifiers.contains($0.persistentModelID) }
    }

    private static func linked<Row: PersistentModel>(
        _ row: PredicateExpressions.Variable<Row>, by link: KeyPath<Row, Person> & Sendable,
        to person: PersistentIdentifier
    ) -> some StandardPredicateExpression<Bool> {
        PredicateExpressions.build_Equal(
            lhs: PredicateExpressions.build_KeyPath(
                root: PredicateExpressions.build_KeyPath(root: row, keyPath: link),
                keyPath: \Person.persistentModelID),
            rhs: PredicateExpressions.build_Arg(person))
    }
}
