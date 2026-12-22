import Foundation
import PracticeVocabulary
import SwiftData

/// Something to reach on the days it is for: a tempo, a clean streak, a
/// time, or anything the person writes (``Aim``). A tempo or a streak
/// names the one item whose reps count toward it. Only a goal in words
/// keeps words: the app says a measured one from its aim, so what it says
/// never disagrees with what checks it off.
@Model
public final class Goal: PracticeItemColumns {
    // `goals(for:on:)` asks for a person's goals still open on a day: few
    // end on or after it, where most of a person's history began before it.
    #Index<Goal>([\.person, \.lastDayValue])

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
    var dayValue: Int
    /// The last day it runs, as a ``DayNumber`` raw value: its own day, or
    /// a teacher's due day, every day between included.
    var lastDayValue: Int
    /// The kind, as a ``Kind`` raw value.
    var kindValue = Kind.text.rawValue
    /// What a goal in words says; nil for a measured goal, which the app
    /// says from its aim.
    var words: String?
    /// Who set it, as a ``Source`` raw value.
    var sourceValue = Source.person.rawValue
    /// A tempo goal's tempo on a song or a section, as a share of the
    /// song's full speed, read as a BPM as its runs are.
    var targetSpeed: Double?
    /// A tempo goal's tempo on a scale or a chord change: its metronome's
    /// BPM.
    var targetBPM: Int?
    /// A streak goal's clean runs in a row.
    var targetCount: Int?
    /// A time goal's minutes of practice.
    var targetMinutes: Int?
    /// What kind of item it is for, as a ``PracticeItemKind`` raw value;
    /// nil for a goal on none.
    var itemKindValue: String?
    /// The song it is for.
    var itemSong: SongRecord?
    /// The section it is for, one way: a section names no song, which is
    /// the section's.
    var itemSection: SectionRecord?
    /// The scale or chord change it is for, by its id in the catalogs.
    var itemID: String?
    /// Whether it was met.
    public internal(set) var isDone = false
    /// When it was added.
    public internal(set) var createdAt = Date.now

    /// A goal for `person` on `day`, aiming at `aim`; its item is kept by
    /// the journal.
    init(person: Person, day: DayNumber, aim: Aim, source: Source) {
        self.person = person
        dayValue = day.rawValue
        lastDayValue = day.rawValue
        kindValue = aim.kind.rawValue
        sourceValue = source.rawValue
        words = aim.words
        keptTarget = aim.target
    }

    /// The kind.
    public var kind: Kind { Kind(rawValue: kindValue) ?? .text }
    /// What it aims at. A row the journal didn't write, which the
    /// invariant check counts, reads as its words.
    public var aim: Aim {
        Aim(kind: kind, words: words, target: keptTarget, item: keptItem) ?? .words(words ?? "")
    }
    /// Its one number, in the column named for what it counts; nil with
    /// none, or with more than one, which no aim is.
    var keptTarget: KeptTarget? {
        get {
            KeptTarget(
                kept: [
                    targetSpeed.map { .tempo(.speed($0)) }, targetBPM.map { .tempo(.bpm($0)) },
                    targetCount.map(KeptTarget.count), targetMinutes.map(KeptTarget.minutes),
                ])
        }
        set {
            (targetSpeed, targetBPM, targetCount, targetMinutes) = (nil, nil, nil, nil)
            switch newValue {
            case .tempo(.speed(let speed)): targetSpeed = speed
            case .tempo(.bpm(let bpm)): targetBPM = bpm
            case .count(let count): targetCount = count
            case .minutes(let minutes): targetMinutes = minutes
            case nil: break
            }
        }
    }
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
}
