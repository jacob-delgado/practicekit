import Foundation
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

/// A suggestion from the coach the person took ("Slow down 10 BPM").
@Model
public final class HelpTaken {
    /// The identity.
    public var id = UUID()
    /// Who took it: a ``Person/id``.
    public var personID = UUID()
    /// The session it was taken in: a ``PracticeSession/id``.
    public var sessionID = UUID()
    /// The suggestion, as shown.
    public var suggestion = ""
    /// When it was taken.
    public var at = Date.now

    /// `suggestion` taken by `personID` in `sessionID` at `date`.
    public init(personID: UUID, sessionID: UUID, suggestion: String, at date: Date) {
        self.personID = personID
        self.sessionID = sessionID
        self.suggestion = suggestion
        at = date
    }
}

/// How one song felt in one session.
@Model
public final class SongRating {
    /// The identity.
    public var id = UUID()
    /// Who rated: a ``Person/id``.
    public var personID = UUID()
    /// The session: a ``PracticeSession/id``.
    public var sessionID = UUID()
    /// The song, by its folder relative to the library.
    public var songPath = ""
    /// How it felt, as a ``PracticeSession/Feeling`` raw value.
    public var feelingValue = PracticeSession.Feeling.aboutRight.rawValue

    /// `songPath` felt `feeling` in `sessionID`.
    public init(personID: UUID, sessionID: UUID, songPath: String, feeling: PracticeSession.Feeling)
    {
        self.personID = personID
        self.sessionID = sessionID
        self.songPath = songPath
        feelingValue = feeling.rawValue
    }
}

/// Version 4 adds ``LessonDay``, ``HelpTaken`` and ``SongRating``.
public enum JournalSchemaV4: VersionedSchema {
    /// 4.0.0.
    public static let versionIdentifier = Schema.Version(4, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV3.models + [LessonDay.self, HelpTaken.self, SongRating.self]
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

    /// Records that `person` took `suggestion` during `session`.
    public func recordHelpTaken(
        _ suggestion: String, in session: PracticeSession, for person: Person, at date: Date
    ) throws {
        try write {
            context.insert(
                HelpTaken(
                    personID: person.id, sessionID: session.id, suggestion: suggestion, at: date))
        }
    }

    /// The suggestions taken in `session`, in the order they were taken.
    public func helpTaken(in session: PracticeSession) throws -> [String] {
        let id = session.id
        return try context.fetch(
            FetchDescriptor<HelpTaken>(
                predicate: #Predicate { $0.sessionID == id }, sortBy: [SortDescriptor(\.at)])
        ).map(\.suggestion)
    }

    /// The suggestions `person` took in `interval`, oldest first, each with
    /// when: for seeing what changed after one.
    public func helpTaken(for person: Person, in interval: DateInterval) throws -> [TakenHelp] {
        let id = person.id
        let start = interval.start
        let end = interval.end
        return try context.fetch(
            FetchDescriptor<HelpTaken>(
                predicate: #Predicate { $0.personID == id && $0.at >= start && $0.at < end },
                sortBy: [SortDescriptor(\.at)])
        ).map { TakenHelp(suggestion: $0.suggestion, at: $0.at) }
    }

    /// Rates how `songPath` felt in `session`, replacing an earlier rating.
    public func rate(
        song songPath: String, in session: PracticeSession, for person: Person,
        feeling: PracticeSession.Feeling
    ) throws {
        try write {
            let id = session.id
            let existing = try context.fetch(
                FetchDescriptor<SongRating>(
                    predicate: #Predicate { $0.sessionID == id && $0.songPath == songPath }))
            for rating in existing { context.delete(rating) }
            context.insert(
                SongRating(personID: person.id, sessionID: id, songPath: songPath, feeling: feeling)
            )
        }
    }

    /// Each song's rating in `session`, by song.
    public func songRatings(in session: PracticeSession) throws -> [String: PracticeSession.Feeling]
    {
        let id = session.id
        let ratings = try context.fetch(
            FetchDescriptor<SongRating>(predicate: #Predicate { $0.sessionID == id }))
        return Dictionary(
            ratings.compactMap { rating in
                PracticeSession.Feeling(rawValue: rating.feelingValue).map { (rating.songPath, $0) }
            }, uniquingKeysWith: { _, last in last })
    }

    /// Removes `person`'s lesson days, help shown and taken, and song ratings.
    func removeLessonsAndRatings(of person: Person) throws {
        let id = person.id
        try context.delete(model: LessonDay.self, where: #Predicate { $0.personID == id })
        try context.delete(model: HelpTaken.self, where: #Predicate { $0.personID == id })
        try context.delete(model: HelpShown.self, where: #Predicate { $0.personID == id })
        try context.delete(model: SongRating.self, where: #Predicate { $0.personID == id })
    }
}

/// A suggestion taken, and when.
public struct TakenHelp: Equatable, Sendable {
    /// The suggestion, as shown.
    public let suggestion: String
    /// When it was taken.
    public let at: Date

    /// `suggestion` taken at `date`.
    public init(suggestion: String, at date: Date) {
        self.suggestion = suggestion
        at = date
    }
}
