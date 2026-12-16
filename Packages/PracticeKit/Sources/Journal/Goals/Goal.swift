import Foundation
import PracticeVocabulary
import SwiftData

/// Something to reach on the days it is for: a tempo, a clean streak, a
/// time, or anything the person writes. A goal with a number names the one
/// item whose reps count toward it.
@Model
public final class Goal: PracticeItemColumns {
    #Index<Goal>([\.person, \.dayValue])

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
    public internal(set) var id = UUID()
    /// Whose goal it is.
    public internal(set) var person: Person
    /// The day it is for, as a ``DayNumber`` raw value.
    var dayValue = 0
    /// The last day it runs, as a ``DayNumber`` raw value: its own day, or
    /// a teacher's due day, every day between included.
    var lastDayValue = 0
    /// The kind, as a ``Kind`` raw value.
    var kindValue = Kind.text.rawValue
    /// What it says.
    public internal(set) var text = ""
    /// Who set it, as a ``Source`` raw value.
    var sourceValue = Source.person.rawValue
    /// The number to reach: a tempo, clean runs in a row, or minutes; nil
    /// for a goal in words.
    public internal(set) var target: Int?
    /// What kind of item it is for, as a ``PracticeItemKind`` raw value;
    /// nil for a goal on none.
    var itemKindValue: String?
    /// The song it is for.
    var itemSong: SongRecord?
    /// The section it is for, by identity: a section names no song, which
    /// is the section's.
    var itemSectionID: String?
    /// The scale or chord change it is for, by its id in the catalogs.
    var itemID: String?
    /// Whether it was met.
    public internal(set) var isDone = false
    /// When it was added.
    public internal(set) var createdAt = Date.now

    /// A goal for `person` on `day`.
    init(person: Person, day: DayNumber, kind: Kind, text: String, source: Source) {
        self.person = person
        dayValue = day.rawValue
        lastDayValue = day.rawValue
        kindValue = kind.rawValue
        self.text = text
        sourceValue = source.rawValue
    }

    /// The kind.
    public var kind: Kind { Kind(rawValue: kindValue) ?? .text }
    /// Who set it.
    public var source: Source { Source(rawValue: sourceValue) ?? .person }

    /// The day it is for: the day it was added on, or a teacher's goal
    /// taken in.
    public var day: DayNumber { DayNumber(kept: dayValue) }

    /// The last day a teacher's goal runs, every day from ``day`` to it
    /// included; nil for a goal on its day alone.
    public var dueBy: DayNumber? {
        lastDayValue > dayValue ? DayNumber(kept: lastDayValue) : nil
    }

    /// The item whose reps count toward it; nil for a goal on none.
    public var item: PracticeItem? { keptItem }
}
