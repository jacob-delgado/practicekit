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
