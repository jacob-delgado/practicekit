import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// The goals of `person` on the day containing `date`, in the order
    /// added: those for that day, and each teacher's goal that runs
    /// through it.
    public func goals(
        for person: Person, on date: Date, calendar: Calendar = .current
    ) throws -> [Goal] {
        let personID = person.persistentModelID
        let day = DayNumber(date, in: calendar).rawValue
        return try context.fetch(
            FetchDescriptor<Goal>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue <= day
                        && $0.lastDayValue >= day
                },
                sortBy: [SortDescriptor(\.createdAt)]))
    }

    /// Adds a goal for `person` on the day containing `date`, aiming at
    /// `aim`: a tempo on a song or section as a speed, on a scale or chord
    /// change as a metronome's BPM (``Failure/wrongKindOfTempo``), on a
    /// song or a section of one ready (``Failure/songUnknown``). A goal
    /// `due` on a later day runs every day until that one, as a teacher's
    /// does.
    @discardableResult
    public func addGoal(
        _ aim: Goal.Aim, source: Goal.Source, for person: Person, on date: Date,
        by due: Date? = nil, calendar: Calendar = .current
    ) throws -> Goal {
        try write {
            try insertGoal(
                aim, source: source, for: person, on: date,
                by: due.map { DayNumber($0, in: calendar) }, calendar: calendar)
        }
    }

    /// ``addGoal(_:source:for:on:by:calendar:)``'s change, within a write.
    @discardableResult
    func insertGoal(
        _ aim: Goal.Aim, source: Goal.Source, for person: Person, on date: Date,
        by due: DayNumber? = nil, calendar: Calendar = .current
    ) throws -> Goal {
        guard aim.tempoFitsItsItem else { throw Failure.wrongKindOfTempo }
        let day = DayNumber(date, in: calendar)
        let goal = Goal(person: person, day: day, aim: aim, source: source)
        context.insert(goal)
        if let item = aim.item { try keep(item, in: goal) }
        if let due, due > day {
            goal.lastDayValue = due.rawValue
        }
        return goal
    }

    /// Marks `goal` met or not.
    public func setDone(_ goal: Goal, _ isDone: Bool) throws {
        try write {
            goal.isDone = isDone
        }
    }

    /// Marks `goals` met, in one save.
    public func checkOff(_ goals: [Goal]) throws {
        guard !goals.isEmpty else { return }
        try write {
            for goal in goals { goal.isDone = true }
        }
    }

    /// Removes `goal`.
    public func remove(_ goal: Goal) throws {
        try write {
            context.delete(goal)
        }
    }
}
