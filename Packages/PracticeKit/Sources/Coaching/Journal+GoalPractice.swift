import Foundation
import Journal
import Practice
import PracticeVocabulary

extension Journal {
    /// `person`'s practice as goals measure it, on the days from `first`
    /// through `now`'s in `calendar`: what each step's reps worked on and
    /// the minutes practiced, in the sessions on those days, each on the
    /// day it began where it began.
    public func practice(
        of person: Person, from first: DayNumber, asOf now: Date, calendar: Calendar
    ) throws -> PracticeProgress.DayTotals {
        let start = first.start(in: calendar)
        let sessions = try sessions(
            for: person, onDaysIn: DateInterval(start: start, end: max(start, now)),
            calendar: calendar)
        let steps = sessions.flatMap { itemReps(of: $0) }.map { item, reps in
            PracticeProgress.ItemReps(
                item: item,
                reps: reps.map {
                    PracticeProgress.Rep(
                        isClean: $0.isClean, isColdRun: $0.isColdRun, tempo: $0.tempo,
                        songTempo: $0.songTempo)
                })
        }
        let seconds = sessions.compactMap(\.practicedSeconds).reduce(0, +)
        return PracticeProgress.DayTotals(steps: steps, minutes: Int(seconds / 60))
    }
}

extension Goal.Aim {
    /// What checks the aim off; nil for words, ticked off by hand.
    public var target: PracticeProgress.Target? {
        switch self {
        case .words: nil
        case .tempo(let tempo, let item): .tempo(tempo, on: item)
        case .streak(let count, let item): .streak(count: count, on: item)
        case .minutes(let minutes): .minutes(minutes)
        }
    }
}

/// The practice a day's goals are measured by (docs/design.md, *Today*:
/// tempo, clean streak, time goals): the day's, or, for a teacher's goal
/// running longer, since the day it was taken in.
public struct GoalPractice: Sendable {
    /// None yet: nothing practiced.
    public static let none = GoalPractice(day: .init(steps: [], minutes: 0), since: [:])

    /// The day's practice.
    public let day: PracticeProgress.DayTotals
    /// The practice since each earlier first day of a goal running through
    /// the day, by that first day.
    private let since: [DayNumber: PracticeProgress.DayTotals]

    fileprivate init(
        day: PracticeProgress.DayTotals, since: [DayNumber: PracticeProgress.DayTotals]
    ) {
        self.day = day
        self.since = since
    }

    /// The practice `goal` is measured by, and the earlier day it is
    /// measured from; nil when it is the day's.
    public func totals(for goal: Goal) -> (practice: PracticeProgress.DayTotals, since: DayNumber?)
    {
        guard let since = since[goal.day] else { return (day, nil) }
        return (since, goal.day)
    }

    /// Whether `goal`'s number is reached, `cleanToPass` clean in a row
    /// passing a tempo; never for a goal in words.
    private func hasMet(_ goal: Goal, cleanToPass: Int) -> Bool {
        guard let target = goal.aim.target else { return false }
        return totals(for: goal).practice.isMet(target, cleanToPass: cleanToPass)
    }

    /// Those of `goals` not yet checked off whose number is reached.
    public func goalsMet(among goals: [Goal], cleanToPass: Int) -> [Goal] {
        goals.filter { !$0.isDone && hasMet($0, cleanToPass: cleanToPass) }
    }
}

extension Journal {
    /// The practice `goals`, `person`'s on the day of `date`, are measured
    /// by as of `now`: the day's, and since each earlier first day of a
    /// goal running through it.
    public func goalPractice(
        of goals: [Goal], for person: Person, onDayOf date: Date, asOf now: Date,
        calendar: Calendar = .current
    ) throws -> GoalPractice {
        let day = DayNumber(date, in: calendar)
        let practice = try practice(of: person, from: day, asOf: now, calendar: calendar)
        var since: [DayNumber: PracticeProgress.DayTotals] = [:]
        for first in Set(goals.map(\.day)) where first < day {
            since[first] = try self.practice(of: person, from: first, asOf: now, calendar: calendar)
        }
        return GoalPractice(day: practice, since: since)
    }

    /// Checks off each of `goals`, `person`'s on the day of `date`, that
    /// their practice as of `now` has met, in one save
    /// (``GoalPractice/goalsMet(among:cleanToPass:)``): a goal met stays
    /// checked, one checked by hand is left alone, and one in words is
    /// checked off by hand only.
    public func checkOffGoalsMet(
        _ goals: [Goal], of person: Person, onDayOf date: Date, asOf now: Date,
        cleanToPass: Int, calendar: Calendar = .current
    ) throws {
        let practice = try goalPractice(
            of: goals, for: person, onDayOf: date, asOf: now, calendar: calendar)
        try checkOff(practice.goalsMet(among: goals, cleanToPass: cleanToPass))
    }
}
