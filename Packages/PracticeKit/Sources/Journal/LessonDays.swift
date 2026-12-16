import Foundation
import PracticeVocabulary
import SwiftData

/// A day the person had a lesson, and how the lesson went.
@Model
public final class LessonDay {
    /// The identity.
    public var id = UUID()
    /// Whose lesson: a ``Person/id``.
    public var personID = UUID()
    /// The start of the lesson's day.
    public var day = Date.now
    /// How the lesson felt, as a ``PracticeSession/Feeling`` raw value.
    public var feelingValue: String?
    /// The person's note about the lesson.
    public var note = ""

    /// A lesson on `day` for `personID`.
    public init(personID: UUID, day: Date) {
        self.personID = personID
        self.day = day
    }

    /// How the lesson felt.
    public var feeling: PracticeSession.Feeling? {
        get { feelingValue.flatMap(PracticeSession.Feeling.init) }
        set { feelingValue = newValue?.rawValue }
    }
}

extension Journal {
    /// Marks or unmarks `date`'s day as a lesson day for `person`.
    public func setLessonDay(
        _ isLesson: Bool, on date: Date, for person: Person, calendar: Calendar = .current
    ) throws {
        try write { try markLessonDay(isLesson, on: date, for: person, calendar: calendar) }
    }

    /// ``setLessonDay(_:on:for:calendar:)``'s change, within a write.
    func markLessonDay(
        _ isLesson: Bool, on date: Date, for person: Person, calendar: Calendar = .current
    ) throws {
        let day = calendar.startOfDay(for: date)
        let existing = try lesson(on: day, for: person, calendar: calendar)
        if isLesson, existing == nil {
            context.insert(LessonDay(personID: person.id, day: day))
        } else if !isLesson, let existing {
            context.delete(existing)
        }
    }

    /// `person`'s lesson on `date`'s day, if it was a lesson day.
    public func lesson(
        on date: Date, for person: Person, calendar: Calendar = .current
    ) throws
        -> LessonDay?
    {
        let id = person.id
        let day = calendar.startOfDay(for: date)
        return try context.fetch(
            FetchDescriptor<LessonDay>(predicate: #Predicate { $0.personID == id && $0.day == day })
        ).first
    }

    /// The starts of `person`'s lesson days within `interval`.
    public func lessonDays(for person: Person, in interval: DateInterval) throws -> Set<Date> {
        let id = person.id
        let start = interval.start
        let end = interval.end
        let lessons = try context.fetch(
            FetchDescriptor<LessonDay>(
                predicate: #Predicate { $0.personID == id && $0.day >= start && $0.day < end }))
        return Set(lessons.map(\.day))
    }

    /// Rates the lesson on `date`'s day, marking it a lesson day if needed.
    public func rateLesson(
        on date: Date, for person: Person, feeling: PracticeSession.Feeling?, note: String,
        calendar: Calendar = .current
    ) throws {
        try write {
            try markLessonDay(true, on: date, for: person, calendar: calendar)
            guard let lesson = try lesson(on: date, for: person, calendar: calendar) else { return }
            lesson.feeling = feeling
            lesson.note = note
        }
    }

    /// Removes `person`'s lesson days.
    func removeLessons(of person: Person) throws {
        let id = person.id
        try context.delete(model: LessonDay.self, where: #Predicate { $0.personID == id })
    }
}
