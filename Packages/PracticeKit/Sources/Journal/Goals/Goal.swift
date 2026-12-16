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
    #Index<Goal>([\.person, \.dayValue])

    /// What kind of goal it is.
    public enum Kind: String, CaseIterable, Sendable {
        case tempo, streak, time, text
    }

    /// What a goal aims at, and so what checks it off.
    public enum Aim: Hashable, Sendable {
        /// Words, ticked off by hand: the person's or a teacher's.
        case words(String)
        /// The method's clean runs in a row on `item`, at `bpm` or faster.
        case tempo(bpm: Int, on: PracticeItem)
        /// `count` clean runs in a row on `item`.
        case streak(count: Int, on: PracticeItem)
        /// `minutes` of practice.
        case minutes(Int)

        /// The kind of goal it is kept as.
        public var kind: Kind {
            switch self {
            case .words: .text
            case .tempo: .tempo
            case .streak: .streak
            case .minutes: .time
            }
        }

        /// The item whose reps count toward it; nil for words or minutes.
        public var item: PracticeItem? {
            switch self {
            case .tempo(_, let item), .streak(_, let item): item
            case .words, .minutes: nil
            }
        }

        /// Its number to reach: a tempo, clean runs in a row, or minutes;
        /// nil for words.
        public var target: Int? {
            switch self {
            case .words: nil
            case .tempo(let number, _), .streak(let number, _), .minutes(let number): number
            }
        }

        /// Its words; nil for a measured aim, which keeps none.
        var words: String? {
            if case .words(let words) = self { words } else { nil }
        }

        /// How it reads: its words, or what it measures with its item's
        /// name, as `name` gives it, and the method's `cleanInARow` for a
        /// tempo. Every measured aim reads one way, wherever it came from.
        public func said(cleanInARow: Int, naming name: (PracticeItem) -> String) -> String {
            switch self {
            case .words(let words): words
            case .tempo(let bpm, let item):
                "\(name(item)): \(cleanInARow) clean in a row at \(bpm) BPM"
            case .streak(let count, let item): "\(name(item)): \(count) clean in a row"
            case .minutes(let minutes): "\(minutes) minutes of practice"
            }
        }

        /// The aim of `kind` kept as `words`, `target` and `item`; nil when
        /// they don't make one, as a row the journal didn't write.
        init?(kind: Kind, words: String?, target: Int?, item: PracticeItem?) {
            switch (kind, words, target, item) {
            case (.text, let words?, nil, nil): self = .words(words)
            case (.tempo, nil, let bpm?, let item?): self = .tempo(bpm: bpm, on: item)
            case (.streak, nil, let count?, let item?): self = .streak(count: count, on: item)
            case (.time, nil, let minutes?, nil): self = .minutes(minutes)
            default: return nil
            }
        }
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
    /// What a goal in words says; nil for a measured goal, which the app
    /// says from its aim.
    var words: String?
    /// Who set it, as a ``Source`` raw value.
    var sourceValue = Source.person.rawValue
    /// The number to reach: a tempo, clean runs in a row, or minutes; nil
    /// for a goal in words.
    var target: Int?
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

    /// A goal for `person` on `day`, aiming at `aim`; its item is kept by
    /// the journal.
    init(person: Person, day: DayNumber, aim: Aim, source: Source) {
        self.person = person
        dayValue = day.rawValue
        lastDayValue = day.rawValue
        kindValue = aim.kind.rawValue
        words = aim.words
        target = aim.target
        sourceValue = source.rawValue
    }

    /// The kind.
    public var kind: Kind { Kind(rawValue: kindValue) ?? .text }
    /// What it aims at. A row the journal didn't write, which the
    /// invariant check counts, reads as its words.
    public var aim: Aim {
        Aim(kind: kind, words: words, target: target, item: keptItem) ?? .words(words ?? "")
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
