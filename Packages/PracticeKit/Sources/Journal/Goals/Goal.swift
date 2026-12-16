import Foundation
import PracticeVocabulary
import SwiftData

/// Something to reach on the days it is for: a tempo, a clean streak, a
/// time, or anything the person writes. A goal with a number names the one
/// item whose reps count toward it.
@Model
public final class Goal {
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

    /// What kind of item a goal is for, as it keeps one.
    enum ItemKind: String, CaseIterable {
        case song, section, scale, change
    }

    /// The identity.
    public var id = UUID()
    /// Whose goal it is.
    public var person: Person
    /// The day it is for, as a ``DayNumber`` raw value.
    var dayValue = 0
    /// The last day it runs, as a ``DayNumber`` raw value: its own day, or
    /// a teacher's due day, every day between included.
    var lastDayValue = 0
    /// The kind, as a ``Kind`` raw value.
    public var kindValue = Kind.text.rawValue
    /// What it says.
    public var text = ""
    /// Who set it, as a ``Source`` raw value.
    public var sourceValue = Source.person.rawValue
    /// The number to reach: a tempo, clean runs in a row, or minutes; nil
    /// for a goal in words.
    public var target: Int?
    /// What kind of item it is for, as an ``ItemKind`` raw value; nil for
    /// a goal on none.
    var itemKindValue: String?
    /// The song it is for.
    var itemSong: SongRecord?
    /// The section it is for, by identity: a section names no song, which
    /// is the section's.
    var itemSectionID: String?
    /// The scale or chord change it is for, by its id in the catalogs.
    var itemID: String?
    /// Whether it was met.
    public var isDone = false
    /// When it was added.
    public var createdAt = Date.now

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
    public var item: PracticeItem? {
        switch itemKindValue.flatMap(ItemKind.init(rawValue:)) {
        case .song: itemSong.map { .song($0.songID) }
        case .section: itemSectionID.map { .section(id: $0) }
        case .scale: itemID.map { .scale(id: $0) }
        case .change: itemID.map { .change(id: $0) }
        case nil: nil
        }
    }
}
