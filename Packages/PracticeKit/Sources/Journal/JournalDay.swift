import Foundation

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
        let sessions = Dictionary(grouping: try sessions(for: person, in: interval)) {
            calendar.startOfDay(for: $0.startedAt)
        }
        let plays = Dictionary(grouping: try countedPlays(for: person, in: interval)) {
            calendar.startOfDay(for: $0.startedAt)
        }
        return Set(sessions.keys).union(plays.keys)
            .map {
                JournalDay(day: $0, sessions: sessions[$0] ?? [], countedPlays: plays[$0] ?? [])
            }
            .sorted { $0.day > $1.day }
    }

    /// Where `date` falls in `person`'s blocks of `blockWeeks` weeks, or nil
    /// before they first practiced.
    public func blockPosition(
        for person: Person, at date: Date, blockWeeks: Int, calendar: Calendar = .current
    ) throws -> BlockPosition? {
        let all = try sessions(
            for: person, in: DateInterval(start: .distantPast, end: .distantFuture))
        guard let first = all.first, blockWeeks > 0 else { return nil }
        let start = calendar.startOfDay(for: first.startedAt)
        let days =
            calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day
            ?? 0
        guard days >= 0 else { return nil }
        let weeks = days / 7
        return BlockPosition(block: weeks / blockWeeks + 1, week: weeks % blockWeeks + 1)
    }
}
