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

    /// Adds a goal for `person` on the day containing `date`: a number to
    /// reach (`target`) on an item (`item`) when it has them. A goal `due`
    /// on a later day runs every day until that one, as a teacher's does.
    @discardableResult
    public func addGoal(
        _ text: String, kind: Goal.Kind, target: Int? = nil, item: PracticeItem? = nil,
        source: Goal.Source, for person: Person, on date: Date, by due: Date? = nil,
        calendar: Calendar = .current
    ) throws -> Goal {
        try write {
            try insertGoal(
                text, kind: kind, target: target, item: item, source: source, for: person, on: date,
                by: due.map { DayNumber($0, in: calendar) }, calendar: calendar)
        }
    }

    /// ``addGoal(_:kind:target:item:source:for:on:by:calendar:)``'s change,
    /// within a write.
    @discardableResult
    func insertGoal(
        _ text: String, kind: Goal.Kind, target: Int? = nil, item: PracticeItem? = nil,
        source: Goal.Source, for person: Person, on date: Date, by due: DayNumber? = nil,
        calendar: Calendar = .current
    ) throws -> Goal {
        let day = DayNumber(date, in: calendar)
        let goal = Goal(person: person, day: day, kind: kind, text: text, source: source)
        context.insert(goal)
        goal.target = target
        if let item { try keep(item, in: goal) }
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

    /// Removes `goal`.
    public func remove(_ goal: Goal) throws {
        try write {
            context.delete(goal)
        }
    }
}
