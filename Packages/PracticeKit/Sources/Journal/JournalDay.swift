import Foundation
import PracticeVocabulary
import SwiftData

/// One day of a person's journal, computed from what was recorded.
public struct JournalDay: Identifiable {
    /// A full day of practice or a short one (still a practice day).
    public enum Kind: Equatable, Sendable {
        case full, short
    }

    /// The day, at its start.
    public let day: Date
    /// The sessions finished that day, oldest first.
    public let sessions: [PracticeSession]
    /// Playing that day the person counted as practice, oldest first.
    public let countedPlays: [PlayTime]

    init(day: Date, sessions: [PracticeSession], countedPlays: [PlayTime] = []) {
        self.day = day
        self.sessions = sessions
        self.countedPlays = countedPlays
    }

    /// The identity: the day.
    public var id: Date { day }

    /// Seconds practiced, without pauses, with playing counted as practice.
    public var practicedSeconds: Double {
        sessions.compactMap(\.practicedSeconds).reduce(0, +)
            + countedPlays.map(\.seconds).reduce(0, +)
    }

    /// Clean reps, not counting cold runs.
    public var cleanReps: Int { reps.filter { !$0.isColdRun && $0.isClean }.count }
    /// Missed reps, not counting cold runs.
    public var missedReps: Int { reps.filter { !$0.isColdRun && !$0.isClean }.count }

    /// The minutes practiced that make a day full; fewer make it short.
    public static let fullDayMinutes = 10

    /// A day of ``fullDayMinutes`` or more is full; less is short.
    public var kind: Kind {
        practicedSeconds >= Double(Self.fullDayMinutes * 60) ? .full : .short
    }

    private var reps: [RepRecord] {
        sessions.flatMap { $0.orderedSteps.flatMap(\.orderedReps) }
    }
}

/// A day on the journal's calendar as it stands at a moment: gone by,
/// today, or still to come, which can't have been practiced yet; and what
/// its practice mark says.
public struct CalendarDay: Equatable, Sendable {
    /// Where a day falls against the day it is.
    public enum When: Equatable, Sendable {
        case past, today, toCome
    }

    /// Where it falls.
    public let when: When
    /// What its mark says: "practiced" or "short practice"; with none,
    /// "still to come" after today, where an empty mark read as a day
    /// missed, else "no practice".
    public let meaning: String

    /// `date`, practiced as `practice`, seen at `now` on `calendar`.
    public init(on date: Date, practice: JournalDay.Kind?, at now: Date, calendar: Calendar) {
        if calendar.isDate(date, inSameDayAs: now) {
            when = .today
        } else if date > calendar.startOfDay(for: now) {
            when = .toCome
        } else {
            when = .past
        }
        meaning =
            switch practice {
            case .full: "practiced"
            case .short: "short practice"
            case nil: when == .toCome ? "still to come" : "no practice"
            }
    }
}

/// Where a date falls in the practice blocks, counted from the first day
/// practiced.
public struct BlockPosition: Equatable, Sendable {
    /// The block, from 1.
    public let block: Int
    /// The week within it, from 1.
    public let week: Int

    /// Week `week` of block `block`.
    public init(block: Int, week: Int) {
        self.block = block
        self.week = week
    }
}

extension Journal {
    /// The days in `interval` on which `person` practiced, newest first.
    public func days(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [JournalDay] {
        Self.days(
            of: try sessions(for: person, in: interval),
            plays: try countedPlays(for: person, in: interval), calendar: calendar)
    }

    /// `sessions` and `plays` counted as practice, by the day each began,
    /// newest first.
    static func days(
        of sessions: [PracticeSession], plays: [PlayTime], calendar: Calendar
    ) -> [JournalDay] {
        let sessions = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.startedAt) }
        let plays = Dictionary(grouping: plays) { calendar.startOfDay(for: $0.startedAt) }
        return Set(sessions.keys).union(plays.keys)
            .map {
                JournalDay(day: $0, sessions: sessions[$0] ?? [], countedPlays: plays[$0] ?? [])
            }
            .sorted { $0.day > $1.day }
    }

    /// The start of the first day `person` practiced before `date`: their
    /// first finished session's, play counted as practice's or lesson
    /// day's, whichever came first; nil before any. One row of each,
    /// however long their history.
    public func firstPracticeDay(
        of person: Person, before date: Date, calendar: Calendar = .current
    ) throws -> Date? {
        let personID = person.persistentModelID
        var play = FetchDescriptor<PlayTime>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.countsAsPractice
                    && $0.startedAt < date
            },
            sortBy: [SortDescriptor(\.startedAt)])
        play.fetchLimit = 1
        let lessonsEnd = DayNumber.rawValues(
            beginningIn: DateInterval(start: .distantPast, end: date), in: calendar
        ).upperBound
        var lesson = FetchDescriptor<LessonDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue < lessonsEnd
            },
            sortBy: [SortDescriptor(\.dayValue)])
        lesson.fetchLimit = 1
        let starts = [
            try firstSession(of: person, before: date)?.startedAt,
            try context.fetch(play).first?.startedAt,
        ]
        .compactMap { $0.map(calendar.startOfDay(for:)) }
        return
            (starts + [try context.fetch(lesson).first?.day.start(in: calendar)].compactMap { $0 })
            .min()
    }

    /// `person`'s first finished session begun before `date`.
    func firstSession(of person: Person, before date: Date) throws -> PracticeSession? {
        try context.fetch(Self.firstSessionWanted(of: person, before: date)).first
    }

    /// The fetch of `person`'s first finished session begun before
    /// `date`, one row, in whichever context reads.
    static func firstSessionWanted(
        of person: Person, before date: Date
    ) -> FetchDescriptor<PracticeSession> {
        let personID = person.persistentModelID
        var first = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.startedAt < date
                    && $0.endedAt != nil
            },
            sortBy: [SortDescriptor(\.startedAt)])
        first.fetchLimit = 1
        return first
    }

    /// Where `date` falls in `person`'s blocks of `blockWeeks` weeks, or nil
    /// before they first practiced.
    public func blockPosition(
        for person: Person, at date: Date, blockWeeks: Int, calendar: Calendar = .current
    ) throws -> BlockPosition? {
        guard let first = try firstSession(of: person, before: .distantFuture) else { return nil }
        return Self.blockPosition(
            of: date, from: first.startedAt, blockWeeks: blockWeeks, calendar: calendar)
    }

    /// Where `date` falls in blocks of `blockWeeks` weeks counted from the
    /// day of `first`, or nil before it.
    static func blockPosition(
        of date: Date, from first: Date, blockWeeks: Int, calendar: Calendar
    ) -> BlockPosition? {
        guard blockWeeks > 0 else { return nil }
        let start = calendar.startOfDay(for: first)
        let days =
            calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day
            ?? 0
        guard days >= 0 else { return nil }
        let weeks = days / 7
        return BlockPosition(block: weeks / blockWeeks + 1, week: weeks % blockWeeks + 1)
    }
}
