import Foundation
import SwiftData

/// Something to reach today: a tempo, a clean streak, a time or count, or
/// anything the person writes.
@Model
public final class Goal {
    /// What kind of goal it is.
    public enum Kind: String, CaseIterable, Sendable {
        case tempo, streak, time, text
    }

    /// Who set it.
    public enum Source: String, CaseIterable, Sendable {
        /// The person themself.
        case person
        /// Their teacher, through a report reply.
        case teacher
        /// PracticeKit, when nothing else is set.
        case suggested
    }

    /// The identity.
    public var id = UUID()
    /// Whose goal it is.
    public var person: Person?
    /// The day it is for, at the start of that day.
    public var day = Date.now
    /// The kind, as a ``Kind`` raw value.
    public var kindValue = Kind.text.rawValue
    /// What it says.
    public var text = ""
    /// Who set it, as a ``Source`` raw value.
    public var sourceValue = Source.person.rawValue
    /// Whether it was met.
    public var isDone = false
    /// When it was added.
    public var createdAt = Date.now

    /// A goal for `person` on `day`.
    public init(person: Person, day: Date, kind: Kind, text: String, source: Source) {
        self.person = person
        self.day = day
        kindValue = kind.rawValue
        self.text = text
        sourceValue = source.rawValue
    }

    /// The kind.
    public var kind: Kind { Kind(rawValue: kindValue) ?? .text }
    /// Who set it.
    public var source: Source { Source(rawValue: sourceValue) ?? .person }
}

/// A goal's number: the tempo to play clean at, the clean reps in a row,
/// or the minutes to practice (docs/design.md, *Data model*: a goal's
/// target). Kept beside the goal by its identity, so adding it changed no
/// earlier model and older journals migrate as they are.
@Model
public final class GoalTarget {
    /// The goal's identity: a ``Goal/id``.
    public var goalID = UUID()
    /// Whose goal: a ``Person/id``.
    public var personID = UUID()
    /// The number.
    public var value = 0

    /// `value` for the goal `goalID` of `personID`.
    public init(goalID: UUID, personID: UUID, value: Int) {
        self.goalID = goalID
        self.personID = personID
        self.value = value
    }
}

/// Version 9 adds ``GoalTarget``.
public enum JournalSchemaV9: VersionedSchema {
    /// 9.0.0.
    public static let versionIdentifier = Schema.Version(9, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV8.models + [GoalTarget.self]
    }
}

/// What a goal with a number is for: a song, a section, a scale or a chord
/// change, by its key (the Practice module reads it). Only that item's reps
/// count toward the goal. Kept beside the goal by its identity, as its
/// target is.
@Model
public final class GoalItem {
    /// The goal's identity: a ``Goal/id``.
    public var goalID = UUID()
    /// Whose goal: a ``Person/id``.
    public var personID = UUID()
    /// The item's key.
    public var key = ""

    /// The item `key` of the goal `goalID` of `personID`.
    public init(goalID: UUID, personID: UUID, key: String) {
        self.goalID = goalID
        self.personID = personID
        self.key = key
    }
}

/// Version 15 adds ``GoalItem``.
public enum JournalSchemaV15: VersionedSchema {
    /// 15.0.0.
    public static let versionIdentifier = Schema.Version(15, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV14.models + [GoalItem.self]
    }
}

/// The last day a teacher's goal runs: from the day it was taken in, its
/// ``Goal/day``, to this one (docs/design.md, *Today's goals*), as a
/// teacher's "by Dec 18" means every day until then. Kept beside the goal
/// by its identity, as its target is.
@Model
public final class GoalDueDay {
    /// The goal's identity: a ``Goal/id``.
    public var goalID = UUID()
    /// Whose goal: a ``Person/id``.
    public var personID = UUID()
    /// The start of the last day it runs.
    public var day = Date.distantPast

    /// The goal `goalID` of `personID`, due by `day`.
    public init(goalID: UUID, personID: UUID, day: Date) {
        self.goalID = goalID
        self.personID = personID
        self.day = day
    }
}

/// The days a goal is on Today, met on whichever its target is reached.
public enum GoalDays: Equatable, Sendable {
    /// One day, at its start: a person's own goal, or PracticeKit's.
    case day(Date)
    /// From the start of the day a teacher's goal was taken in to the
    /// start of the day it is due by, every day between included.
    case until(from: Date, by: Date)

    /// The start of its first day.
    public var first: Date {
        switch self {
        case .day(let day), .until(let day, _): day
        }
    }
}

/// Version 27 adds ``GoalDueDay``.
public enum JournalSchemaV27: VersionedSchema {
    /// 27.0.0.
    public static let versionIdentifier = Schema.Version(27, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV26.models + [GoalDueDay.self]
    }
}
