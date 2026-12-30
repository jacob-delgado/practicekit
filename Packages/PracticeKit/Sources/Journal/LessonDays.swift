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

    /// Marks `date`'s day in `calendar` a lesson day for `person`: the
    /// lesson as marked, not rated and with no note, for Undo to unmark
    /// (``unmarkLesson(_:for:)``), or nil where the day was a lesson day
    /// already, whose rating and note stay.
    public func markLesson(
        on date: Date, for person: Person, calendar: Calendar = .current
    ) throws -> LessonAsLeft? {
        guard try lesson(on: date, for: person, calendar: calendar) == nil else { return nil }
        try write { try markLessonDay(true, on: date, for: person, calendar: calendar) }
        return LessonAsLeft(day: DayNumber(date, in: calendar), feeling: nil, note: "")
    }

    /// Unmarks `person`'s lesson on `date`'s day in `calendar`, its rating
    /// and note with it: what was unmarked, to put back, or nil where the
    /// day wasn't a lesson day.
    public func unmarkLesson(
        on date: Date, for person: Person, calendar: Calendar = .current
    ) throws -> LessonAsLeft? {
        guard let lesson = try lesson(on: date, for: person, calendar: calendar) else {
            return nil
        }
        let unmarked = LessonAsLeft(lesson)
        try write { context.delete(lesson) }
        return unmarked
    }

    /// Unmarks `person`'s lesson on `lesson`'s day while it is as
    /// `lesson` has it: whether it was, as a day rated, written about or
    /// unmarked since keeps what it has now.
    public func unmarkLesson(_ lesson: LessonAsLeft, for person: Person) throws -> Bool {
        guard let now = try self.lesson(on: lesson.day, for: person), LessonAsLeft(now) == lesson
        else { return false }
        try write { context.delete(now) }
        return true
    }

    /// Puts `lesson` back for `person` as it was unmarked: whether it was,
    /// as a day marked again since keeps the rating and note it has now.
    public func putBack(_ lesson: LessonAsLeft, for person: Person) throws -> Bool {
        guard try self.lesson(on: lesson.day, for: person) == nil else { return false }
        try write {
            let putBack = LessonDay(person: person, day: lesson.day)
            putBack.feeling = lesson.feeling
            putBack.note = lesson.note
            context.insert(putBack)
        }
        return true
    }

    /// `person`'s lesson on `date`'s day in `calendar`, if it was a lesson
    /// day.
    public func lesson(
        on date: Date, for person: Person, calendar: Calendar = .current
    ) throws -> LessonDay? {
        try lesson(on: DayNumber(date, in: calendar), for: person)
    }

    /// `person`'s lesson on `day`, if it was a lesson day.
    func lesson(on day: DayNumber, for person: Person) throws -> LessonDay? {
        let id = person.persistentModelID
        let day = day.rawValue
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

/// A lesson as a change left it: its day, how it felt and its note. One
/// unmarked is what ``Journal/putBack(_:for:)`` puts back; one marked or
/// put back is what ``Journal/unmarkLesson(_:for:)`` unmarks, only while
/// the day still has it so.
public struct LessonAsLeft: Equatable, Sendable {
    /// The lesson's day.
    public let day: DayNumber
    /// How it felt; nil if it wasn't rated.
    public let feeling: PracticeSession.Feeling?
    /// What was written about it.
    public let note: String
}

extension LessonAsLeft {
    /// `lesson` as it is now.
    init(_ lesson: LessonDay) {
        self.init(day: lesson.day, feeling: lesson.feeling, note: lesson.note)
    }
}
