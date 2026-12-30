import Foundation
import PracticeVocabulary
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
        /// Someone's current choice about the parent, which they change
        /// as they choose: a section such a row names is retired, as for
        /// history, and the choice kept for it to come back to; a sound
        /// device, the Mac's, is deleted once no choice names it.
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

    /// How a person's rows of one kind go with them.
    struct Removal {
        /// What runs after each statement: a yield, or a test's step.
        typealias Step = () async throws -> Void

        /// Deletes the rows of the person given, a statement at a time,
        /// each saved on its own, running the step given after each;
        /// false when it stopped as its task was cancelled.
        let removeRows: @MainActor (Journal, PersistentIdentifier, Step) async throws -> Bool
        /// Whether any row of the person given is left.
        let hasRows: @MainActor (Journal, PersistentIdentifier) throws -> Bool
    }

    /// The row's model, its link and the parent's model, as the shape
    /// listing names them.
    let model: String
    let link: String
    let parent: String
    let role: Role
    /// How many rows link to a parent that isn't there, read in the
    /// context given.
    let danglingRows: @MainActor (ModelContext) throws -> Int
    /// How many rows link to one of the parents given, read in the
    /// context given: those naming a song still importing.
    let rowsNaming: @MainActor (ModelContext, [PersistentIdentifier]) throws -> Int
    /// How the rows go with a person removed: nil for a link to a song or
    /// a section.
    let removal: Removal?

    /// The link `link` from a row to the person whose it is.
    static func person<Row: PersistentModel>(
        _ link: KeyPath<Row, Person> & Sendable, split: Split<Row> = .whole
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: "person", parent: "Person", role: .history,
            danglingRows: { try dangling(link, among: Person.self, in: $0) },
            rowsNaming: {
                try $0.fetchCount(
                    FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isAmong: $1)))
            },
            removal: Removal(
                removeRows: { journal, person, between in
                    try await journal.removeRows(
                        linkedBy: link, to: person, split: split, between: between)
                },
                hasRows: { journal, person in try journal.hasRows(linkedBy: link, to: person) }))
    }

    /// The link `link` from a person's preferences to them, whose
    /// removal takes the sound devices only they chose in the same write
    /// (``Journal/removePreferences(of:between:)``): a removal cut short there
    /// leaves no device that no choice names.
    static func preferences(
        _ link: KeyPath<PersonPreferences, Person> & Sendable
    ) -> OneWayLink {
        let theirs = person(link)
        return OneWayLink(
            model: theirs.model, link: theirs.link, parent: theirs.parent, role: theirs.role,
            danglingRows: theirs.danglingRows, rowsNaming: theirs.rowsNaming,
            removal: Removal(
                removeRows: { journal, person, between in
                    try await journal.removePreferences(of: person, between: between)
                },
                hasRows: { journal, person in try journal.hasRows(linkedBy: link, to: person) }))
    }

    /// The link `link`, called `name`, from a row to the song it was of.
    static func song<Row: PersistentModel>(
        _ link: KeyPath<Row, SongRecord> & Sendable, named name: String
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: name, parent: "SongRecord",
            role: .history, danglingRows: { try dangling(link, among: SongRecord.self, in: $0) },
            rowsNaming: {
                try $0.fetchCount(
                    FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isAmong: $1)))
            },
            removal: nil)
    }

    /// The link `link`, called `name`, from a row to the song it was of,
    /// if any.
    static func song<Row: PersistentModel>(
        _ link: KeyPath<Row, SongRecord?> & Sendable, named name: String
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: name, parent: "SongRecord",
            role: .history, danglingRows: { try dangling(link, among: SongRecord.self, in: $0) },
            rowsNaming: {
                try $0.fetchCount(
                    FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isAmong: $1)))
            },
            removal: nil)
    }

    /// The link `link`, called `name`, from a row of history to the
    /// section it names, if any.
    static func section<Row: PersistentModel>(
        _ link: KeyPath<Row, SectionRecord?> & Sendable, named name: String
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: name, parent: "SectionRecord",
            role: .history,
            danglingRows: { try dangling(link, among: SectionRecord.self, in: $0) },
            rowsNaming: {
                try $0.fetchCount(
                    FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isAmong: $1)))
            },
            removal: nil)
    }

    /// The link `link`, called `name`, from someone's current choice
    /// about a section to the section: kept as the section is retired.
    static func sectionChoice<Row: PersistentModel>(
        _ link: KeyPath<Row, SectionRecord> & Sendable, named name: String
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: name, parent: "SectionRecord",
            role: .choice,
            danglingRows: { try dangling(link, among: SectionRecord.self, in: $0) },
            rowsNaming: {
                try $0.fetchCount(
                    FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isAmong: $1)))
            },
            removal: nil)
    }

    /// The link `link`, called `name`, from someone's current choice of a
    /// sound device to the device, if any: a device no choice names is
    /// deleted, never retired, as it is the Mac's, not a song's.
    static func soundDeviceChoice<Row: PersistentModel>(
        _ link: KeyPath<Row, SoundDeviceRecord?> & Sendable, named name: String
    ) -> OneWayLink {
        OneWayLink(
            model: String(describing: Row.self), link: name, parent: "SoundDeviceRecord",
            role: .choice,
            danglingRows: { try dangling(link, among: SoundDeviceRecord.self, in: $0) },
            rowsNaming: {
                try $0.fetchCount(
                    FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isAmong: $1)))
            },
            removal: nil)
    }

    private static func dangling<Row: PersistentModel, Parent: PersistentModel>(
        _ link: KeyPath<Row, Parent> & Sendable, among _: Parent.Type, in context: ModelContext
    ) throws -> Int {
        let parents = try context.fetchIdentifiers(FetchDescriptor<Parent>())
        return try context.fetchCount(
            FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isNotAmong: parents)))
    }

    private static func dangling<Row: PersistentModel, Parent: PersistentModel>(
        _ link: KeyPath<Row, Parent?> & Sendable, among _: Parent.Type, in context: ModelContext
    ) throws -> Int {
        let parents = try context.fetchIdentifiers(FetchDescriptor<Parent>())
        return try context.fetchCount(
            FetchDescriptor(predicate: LinkPredicate.rows(whose: link, isNotAmong: parents)))
    }
}

extension Journal {
    /// Every one-way link, each once: the removal, the invariant check's
    /// dangling-link rules and the shape listing's test read it. A
    /// person's removal deletes their rows in this order, their takes
    /// first and then the heaviest, though any order is right, as no row
    /// of theirs points at another of theirs.
    static let oneWayLinks: [OneWayLink] = [
        .person(\TakeRecord.person),
        .person(\PracticeSession.person, split: .quarters(\.startedAt)),
        .person(\Goal.person, split: .yearsOfDays(\.dayValue)),
        .person(\PlayTime.person, split: .years(\.startedAt)),
        .person(\QuizDay.person, split: .yearsOfDays(\.dayValue)),
        .person(\QuizQuestionSummary.person, split: .yearsOfDays(\.dayValue)),
        .person(\ChangeDrill.person),
        .person(\LessonDay.person),
        .person(\CardReview.person, split: .fifties),
        .person(\ScaleProgress.person),
        .person(\Setlist.person),
        .person(\SongProgress.person),
        .person(\SongSetup.person),
        .person(\SavedRig.person),
        .person(\PedalAssignment.person),
        .preferences(\PersonPreferences.person),
        .person(\TheoryLessonDone.person),
        .person(\ReportComment.person),
        .person(\ReportSuggestion.person),
        .person(\TakenBackReplyItem.person),
        .person(\SongDaySummary.person, split: .yearsOfDays(\.dayValue)),
        .person(\SectionDaySummary.person, split: .yearsOfDays(\.dayValue)),
        .song(\ChangeDrill.song, named: "song"),
        .song(\Goal.itemSong, named: "itemSong"),
        .song(\PlayTime.song, named: "song"),
        .song(\PracticeSession.song, named: "song"),
        .song(\ReportSuggestion.itemSong, named: "itemSong"),
        .song(\SessionStep.reviewedSong, named: "reviewedSong"),
        .song(\SetlistEntry.song, named: "song"),
        .song(\SongProgress.song, named: "song"),
        .song(\SongSetup.song, named: "song"),
        .song(\TakeRecord.song, named: "song"),
        .song(\SongDaySummary.song, named: "song"),
        .song(\SectionDaySummary.song, named: "song"),
        .section(\Goal.itemSection, named: "itemSection"),
        .section(\RepRecord.coveredSection, named: "coveredSection"),
        .section(\ReportSuggestion.itemSection, named: "itemSection"),
        .section(\RunThroughRecord.part, named: "part"),
        .section(\RunThroughRecord.slippedPart, named: "slippedPart"),
        .section(\SessionStep.itemSection, named: "itemSection"),
        .sectionChoice(\SectionRig.section, named: "section"),
        .soundDeviceChoice(\PersonPreferences.inputDevice, named: "inputDevice"),
        .soundDeviceChoice(\PersonPreferences.outputDevice, named: "outputDevice"),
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

    /// The rows whose `link` names a parent among `parents`.
    static func rows<Row: PersistentModel, Parent: PersistentModel>(
        whose link: KeyPath<Row, Parent> & Sendable, isAmong parents: [PersistentIdentifier]
    ) -> Predicate<Row> {
        Predicate { row in
            PredicateExpressions.build_contains(
                PredicateExpressions.build_Arg(parents),
                PredicateExpressions.build_KeyPath(
                    root: PredicateExpressions.build_KeyPath(root: row, keyPath: link),
                    keyPath: \Parent.persistentModelID))
        }
    }

    /// The rows whose `link` names a parent, one among `parents`.
    static func rows<Row: PersistentModel, Parent: PersistentModel>(
        whose link: KeyPath<Row, Parent?> & Sendable, isAmong parents: [PersistentIdentifier]
    ) -> Predicate<Row> {
        Predicate { row in
            PredicateExpressions.build_NilCoalesce(
                lhs: PredicateExpressions.build_flatMap(
                    PredicateExpressions.build_KeyPath(root: row, keyPath: link)
                ) { parent in
                    PredicateExpressions.build_contains(
                        PredicateExpressions.build_Arg(parents),
                        PredicateExpressions.build_KeyPath(
                            root: parent, keyPath: \Parent.persistentModelID))
                },
                rhs: PredicateExpressions.build_Arg(false))
        }
    }

    /// The rows whose `link` names a parent not among `parents`.
    static func rows<Row: PersistentModel, Parent: PersistentModel>(
        whose link: KeyPath<Row, Parent> & Sendable, isNotAmong parents: [PersistentIdentifier]
    ) -> Predicate<Row> {
        Predicate { row in
            PredicateExpressions.build_Negation(
                PredicateExpressions.build_contains(
                    PredicateExpressions.build_Arg(parents),
                    PredicateExpressions.build_KeyPath(
                        root: PredicateExpressions.build_KeyPath(root: row, keyPath: link),
                        keyPath: \Parent.persistentModelID)))
        }
    }

    /// The rows whose `link` names a parent, and one not among `parents`.
    static func rows<Row: PersistentModel, Parent: PersistentModel>(
        whose link: KeyPath<Row, Parent?> & Sendable, isNotAmong parents: [PersistentIdentifier]
    ) -> Predicate<Row> {
        Predicate { row in
            PredicateExpressions.build_NilCoalesce(
                lhs: PredicateExpressions.build_flatMap(
                    PredicateExpressions.build_KeyPath(root: row, keyPath: link)
                ) { parent in
                    PredicateExpressions.build_Negation(
                        PredicateExpressions.build_contains(
                            PredicateExpressions.build_Arg(parents),
                            PredicateExpressions.build_KeyPath(
                                root: parent, keyPath: \Parent.persistentModelID)))
                },
                rhs: PredicateExpressions.build_Arg(false))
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
