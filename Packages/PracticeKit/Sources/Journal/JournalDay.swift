import Foundation
import PracticeVocabulary
import SwiftData

/// One day of a person's journal, computed from what was recorded.
public struct JournalDay: Identifiable {
    /// A full day of practice or a short one (still a practice day).
    public enum Kind: Equatable, Sendable {
        case full, short
    }

    /// The day, at its start in the calendar that read it.
    public let day: Date
    /// The day, as the journal counts it.
    let number: DayNumber
    /// The sessions finished that day with practice in them, oldest
    /// first (``PracticeSession/countsAsPractice``).
    public let sessions: [PracticeSession]
    /// Playing that day the person counted as practice, oldest first.
    public let countedPlays: [PlayTime]

    /// The day `number`, starting at `day` in the calendar that read it.
    init(
        _ number: DayNumber, startingAt day: Date, sessions: [PracticeSession],
        countedPlays: [PlayTime] = []
    ) {
        self.number = number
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
/// today, or still to come, which can't have been practiced yet; the
/// mark what it counts as gives it, and what that says.
public struct CalendarDay: Equatable, Sendable {
    /// Where a day falls against the day it is.
    public enum When: Equatable, Sendable {
        case past, today, toCome
    }

    /// The mark a day shows for what it counts as.
    public enum Mark: Equatable, Sendable {
        /// A full day: practiced ``JournalDay/fullDayMinutes`` or more,
        /// or a lesson day, which counts as one.
        case full
        /// Practiced, for less than a full day.
        case short
        /// No practice on a day that could have had some: an empty ring.
        case none
        /// No mark: a day still to come, or one before the person's
        /// history began, where an empty ring read as a day missed.
        case hidden
    }

    /// Where it falls.
    public let when: When
    /// Its mark.
    public let mark: Mark
    /// What its mark says: "practiced" or "short practice"; with neither,
    /// "still to come" after today, "before you started" before the
    /// history began, else "no practice". A lesson day says
    /// so after any practice, and that it counts as a full day where its
    /// practice alone isn't one, so it never reads as no practice.
    public let meaning: String

    /// `date`, practiced as `practice`, and a lesson day as `isLesson`
    /// says, seen at `now` on `calendar`, of a person whose history
    /// began at `historyBegan`, if it is known.
    public init(
        on date: Date, practice: JournalDay.Kind?, isLesson: Bool, historyBegan: Date?,
        at now: Date, calendar: Calendar
    ) {
        if calendar.isDate(date, inSameDayAs: now) {
            when = .today
        } else if date > calendar.startOfDay(for: now) {
            when = .toCome
        } else {
            when = .past
        }
        // What a day without practice that shows no ring is instead.
        let isBeforeTheHistory = historyBegan.map { date < calendar.startOfDay(for: $0) } ?? false
        let unmarked: String? =
            when == .toCome ? "still to come" : isBeforeTheHistory ? "before you started" : nil
        mark = Self.mark(practice, isLesson: isLesson, isUnmarked: unmarked != nil)
        meaning = Self.meaning(practice, isLesson: isLesson, unmarked: unmarked)
    }

    /// The mark of a day practiced as `practice`, a lesson day as
    /// `isLesson` says, which shows no ring without practice when
    /// `isUnmarked`.
    private static func mark(
        _ practice: JournalDay.Kind?, isLesson: Bool, isUnmarked: Bool
    ) -> Mark {
        if isLesson { return .full }
        return switch practice {
        case .full: .full
        case .short: .short
        case nil: isUnmarked ? .hidden : .none
        }
    }

    /// What that mark says: a day without practice that shows no ring is
    /// what `unmarked` says.
    private static func meaning(
        _ practice: JournalDay.Kind?, isLesson: Bool, unmarked: String?
    ) -> String {
        let practiced: String? =
            switch practice {
            case .full: "practiced"
            case .short: "short practice"
            case nil: nil
            }
        guard isLesson else { return practiced ?? unmarked ?? "no practice" }
        let lesson = practice == .full ? "lesson day" : "lesson day, counts as a full day"
        return [practiced, lesson].compactMap(\.self).joined(separator: ", ")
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
    /// The days that begin in `interval` in `calendar` on which `person`
    /// practiced, newest first: each session with practice in it and play
    /// counted as practice on the day it counts for, where it began, read
    /// through their
    /// (person, day) indexes, so a session begun abroad is on its own day
    /// whichever day its start falls on here.
    public func days(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [JournalDay] {
        let days = DayNumber.rawValues(beginningIn: interval, in: calendar)
        return Self.days(
            of: try context.fetch(SessionsWanted(of: person, days: days).oldestFirst()),
            plays: try context.fetch(Self.countedPlaysWanted(of: person, days: days)),
            calendar: calendar)
    }

    /// `sessions` with practice in them and `plays` counted as practice,
    /// by the day each counts for, newest first, each day starting where
    /// `calendar` starts it.
    static func days(
        of sessions: [PracticeSession], plays: [PlayTime], calendar: Calendar
    ) -> [JournalDay] {
        let sessions = Dictionary(grouping: sessions.filter(\.countsAsPractice), by: \.day)
        let plays = Dictionary(grouping: plays, by: \.day)
        return Set(sessions.keys).union(plays.keys).sorted(by: >).map {
            JournalDay(
                $0, startingAt: $0.start(in: calendar), sessions: sessions[$0] ?? [],
                countedPlays: plays[$0] ?? [])
        }
    }

    /// The first day `person` practiced among the days that begin before
    /// `date` in `calendar`: their first session with practice in it's,
    /// play counted as practice's or lesson day's, whichever came first;
    /// nil before any. One row of each, however long their history, but
    /// for sessions that only tuned.
    public func firstPracticeDay(
        of person: Person, before date: Date, calendar: Calendar = .current
    ) throws -> DayNumber? {
        let end = DayNumber.rawValues(
            beginningIn: DateInterval(start: .distantPast, end: date), in: calendar
        ).upperBound
        let personID = person.persistentModelID
        var play = FetchDescriptor<PlayTime>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.countsAsPractice
                    && $0.dayValue < end
            },
            sortBy: [SortDescriptor(\.dayValue)])
        play.fetchLimit = 1
        var lesson = FetchDescriptor<LessonDay>(
            predicate: #Predicate { $0.person.persistentModelID == personID && $0.dayValue < end },
            sortBy: [SortDescriptor(\.dayValue)])
        lesson.fetchLimit = 1
        return [
            try Self.firstSessionDay(of: person, before: end, in: context),
            try context.fetch(play).first?.day, try context.fetch(lesson).first?.day,
        ]
        .compactMap(\.self).min()
    }

    /// The day of `person`'s first session with practice in it, of the
    /// days before `end`, a ``DayNumber`` raw value (every day kept when
    /// nil), read in `context`: their finished sessions by their day, a
    /// few rows at a time, past any that only tuned.
    static func firstSessionDay(
        of person: Person, before end: Int? = nil, in context: ModelContext
    ) throws -> DayNumber? {
        let (personID, end) = (person.persistentModelID, end ?? .max)
        var wanted = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue < end
                    && $0.endedAt != nil
            },
            sortBy: [SortDescriptor(\.dayValue), SortDescriptor(\.startedAt)])
        wanted.fetchLimit = 4
        while true {
            let page = try context.fetch(wanted)
            if let first = page.first(where: \.countsAsPractice) { return first.day }
            guard page.count == wanted.fetchLimit else { return nil }
            wanted.fetchOffset = (wanted.fetchOffset ?? 0) + page.count
        }
    }

    /// Where `date` falls in `person`'s blocks of `blockWeeks` weeks,
    /// counted from the day of their first session with practice in it, or
    /// nil before they first practiced.
    public func blockPosition(
        for person: Person, at date: Date, blockWeeks: Int, calendar: Calendar = .current
    ) throws -> BlockPosition? {
        guard let first = try Self.firstSessionDay(of: person, in: context) else { return nil }
        return Self.blockPosition(
            of: DayNumber(date, in: calendar), from: first, blockWeeks: blockWeeks)
    }

    /// Where `day` falls in blocks of `blockWeeks` weeks counted from
    /// `first`, or nil before it.
    static func blockPosition(
        of day: DayNumber, from first: DayNumber, blockWeeks: Int
    ) -> BlockPosition? {
        guard blockWeeks > 0 else { return nil }
        let days = day.rawValue - first.rawValue
        guard days >= 0 else { return nil }
        let weeks = days / 7
        return BlockPosition(block: weeks / blockWeeks + 1, week: weeks % blockWeeks + 1)
    }
}
