import Foundation
import PracticeVocabulary
import SwiftData

/// A day the person had a lesson, and how the lesson went.
@Model
public final class LessonDay {
    #Index<LessonDay>([\.person, \.dayValue])

    /// The identity.
    public internal(set) var id = UUID()
    /// Whose lesson it was.
    public internal(set) var person: Person
    /// The lesson's day, as a ``DayNumber`` raw value.
    var dayValue: Int
    /// How the lesson felt, as a ``PracticeSession/Feeling`` raw value.
    var feelingValue: String?
    /// The person's note about the lesson.
    public internal(set) var note = ""

    /// `person`'s lesson on `day`.
    init(person: Person, day: DayNumber) {
        self.person = person
        dayValue = day.rawValue
    }

    /// The lesson's day.
    public var day: DayNumber { DayNumber(kept: dayValue) }

    /// How the lesson felt; nil until rated.
    public internal(set) var feeling: PracticeSession.Feeling? {
        get { feelingValue.flatMap(PracticeSession.Feeling.init) }
        set { feelingValue = newValue?.rawValue }
    }
}

extension Journal {
    /// Marks or unmarks `date`'s day in `calendar` as a lesson day for
    /// `person`.
    public func setLessonDay(
        _ isLesson: Bool, on date: Date, for person: Person, calendar: Calendar = .current
    ) throws {
        try write { try markLessonDay(isLesson, on: date, for: person, calendar: calendar) }
    }

    /// ``setLessonDay(_:on:for:calendar:)``'s change, within a write.
    func markLessonDay(
        _ isLesson: Bool, on date: Date, for person: Person, calendar: Calendar = .current
    ) throws {
        let existing = try lesson(on: date, for: person, calendar: calendar)
        if isLesson, existing == nil {
            context.insert(LessonDay(person: person, day: DayNumber(date, in: calendar)))
        } else if !isLesson, let existing {
            context.delete(existing)
        }
    }

    /// `person`'s lesson on `date`'s day in `calendar`, if it was a lesson
    /// day.
    public func lesson(
        on date: Date, for person: Person, calendar: Calendar = .current
    ) throws -> LessonDay? {
        let id = person.persistentModelID
        let day = DayNumber(date, in: calendar).rawValue
        var descriptor = FetchDescriptor<LessonDay>(
            predicate: #Predicate { $0.person.persistentModelID == id && $0.dayValue == day })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// `person`'s lessons on the days that begin within `interval` in
    /// `calendar`, oldest first.
    public func lessons(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [LessonDay] {
        try context.fetch(Self.lessonsWanted(of: person, in: interval, calendar: calendar))
    }

    /// The fetch of `person`'s lessons on the days that begin within
    /// `interval` in `calendar`, oldest first, in whichever context reads.
    static func lessonsWanted(
        of person: Person, in interval: DateInterval, calendar: Calendar
    ) -> FetchDescriptor<LessonDay> {
        lessonsWanted(of: person, days: DayNumber.rawValues(beginningIn: interval, in: calendar))
    }

    /// The fetch of `person`'s lessons on `days`, ``DayNumber`` raw
    /// values, oldest first, in whichever context reads.
    static func lessonsWanted(of person: Person, days: Range<Int>) -> FetchDescriptor<LessonDay> {
        let (id, first, end) = (person.persistentModelID, days.lowerBound, days.upperBound)
        return FetchDescriptor<LessonDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == id && $0.dayValue >= first && $0.dayValue < end
            },
            sortBy: [SortDescriptor(\.dayValue)])
    }

    /// The starts of `person`'s lesson days that begin within `interval`
    /// in `calendar`.
    public func lessonDays(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> Set<Date> {
        Set(
            try lessons(for: person, in: interval, calendar: calendar).map {
                $0.day.start(in: calendar)
            })
    }

    /// Writes `note` as the note of `person`'s lesson on `date`'s day in
    /// `calendar`, keeping how it felt. Nothing where the day isn't a
    /// lesson day: a note marks no day, and one typed as the day was
    /// unmarked elsewhere has no lesson left to go with.
    public func setLessonNote(
        _ note: String, on date: Date, for person: Person, calendar: Calendar = .current
    ) throws {
        try write {
            try lesson(on: date, for: person, calendar: calendar)?.note = note
        }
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
}
