import Foundation
import SwiftData

/// A day's Daily Quiz: written at Start, which uses up the day, and ended
/// when the last question is answered or the person leaves it.
@Model
public final class QuizDay {
    /// The identity.
    public var id = UUID()
    /// Who took it: a ``Person/id``.
    public var personID = UUID()
    /// The day, at its start.
    public var day = Date.now
    /// When Start was pressed.
    public var startedAt = Date.now
    /// When it ended; nil while it is under way.
    public var endedAt: Date?
    /// Whether the person left before the last question.
    public var endedEarly = false

    /// `personID`'s quiz on `day`, started at `date`.
    public init(personID: UUID, day: Date, startedAt date: Date) {
        self.personID = personID
        self.day = day
        startedAt = date
    }
}

/// One question of a day's quiz: which, and how it went.
@Model
public final class QuizAnswer {
    /// The identity.
    public var id = UUID()
    /// Who answered: a ``Person/id``.
    public var personID = UUID()
    /// The quiz's day, at its start.
    public var day = Date.now
    /// Its place in the day's quiz, from 0.
    public var order = 0
    /// The question's id in the bank.
    public var questionID = ""
    /// Its topic, as the quiz names it.
    public var topic = ""
    /// Its rank, 1 (Beginner) to 5 (Expert).
    public var rank = 1
    /// "right", "wrong" or "unanswered".
    public var outcome = ""
    /// The choice given; empty when unanswered.
    public var choice = ""
    /// Seconds spent on it.
    public var seconds = 0.0

    /// An answer to the question `questionID`.
    public init(
        personID: UUID, day: Date, order: Int, questionID: String, topic: String, rank: Int,
        outcome: String, choice: String, seconds: Double
    ) {
        self.personID = personID
        self.day = day
        self.order = order
        self.questionID = questionID
        self.topic = topic
        self.rank = rank
        self.outcome = outcome
        self.choice = choice
        self.seconds = seconds
    }
}

/// Version 10 adds the Daily Quiz: ``QuizDay`` and ``QuizAnswer``.
public enum JournalSchemaV10: VersionedSchema {
    /// 10.0.0.
    public static let versionIdentifier = Schema.Version(10, 0, 0)
    /// Every model in this version.
    public static var models: [any PersistentModel.Type] {
        JournalSchemaV9.models + [QuizDay.self, QuizAnswer.self]
    }
}

extension Journal {
    /// `person`'s quiz on the day of `date`, if they started one.
    public func quizDay(
        for person: Person, on date: Date, calendar: Calendar = .current
    ) throws -> QuizDay? {
        let id = person.id
        let day = calendar.startOfDay(for: date)
        return try context.fetch(
            FetchDescriptor<QuizDay>(predicate: #Predicate { $0.personID == id && $0.day == day })
        ).first
    }

    /// Starts `person`'s quiz for the day of `date`, which uses up the day;
    /// nil if they already started one today.
    public func startQuiz(
        for person: Person, at date: Date, calendar: Calendar = .current
    ) throws -> QuizDay? {
        return try write {
            guard try quizDay(for: person, on: date, calendar: calendar) == nil else { return nil }
            let quiz = QuizDay(
                personID: person.id, day: calendar.startOfDay(for: date), startedAt: date)
            context.insert(quiz)
            return quiz
        }
    }

    /// Keeps `answer`, as soon as it is given.
    public func record(_ answer: QuizAnswer) throws {
        try write {
            context.insert(answer)
        }
    }

    /// Ends `quiz` at `date`.
    public func endQuiz(_ quiz: QuizDay, early: Bool, at date: Date) throws {
        try write {
            quiz.endedAt = date
            quiz.endedEarly = early
        }
    }

    /// Ends every quiz of `person`'s left under way on a day before
    /// `date`: the app quit or stopped before the last question.
    public func endUnfinishedQuizzes(
        for person: Person, before date: Date, calendar: Calendar = .current
    ) throws {
        try write {
            let id = person.id
            let today = calendar.startOfDay(for: date)
            let open = try context.fetch(
                FetchDescriptor<QuizDay>(
                    predicate: #Predicate {
                        $0.personID == id && $0.endedAt == nil && $0.day < today
                    }))
            for quiz in open {
                quiz.endedAt = quiz.startedAt
                quiz.endedEarly = true
            }
        }
    }

    /// `person`'s quiz days in `interval`, oldest first.
    public func quizDays(for person: Person, in interval: DateInterval) throws -> [QuizDay] {
        let id = person.id
        let (start, end) = (interval.start, interval.end)
        return try context.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate { $0.personID == id && $0.day >= start && $0.day < end },
                sortBy: [SortDescriptor(\.day)]))
    }

    /// `person`'s quiz answers in `interval`, in the order asked.
    public func quizAnswers(for person: Person, in interval: DateInterval) throws -> [QuizAnswer] {
        let id = person.id
        let (start, end) = (interval.start, interval.end)
        return try context.fetch(
            FetchDescriptor<QuizAnswer>(
                predicate: #Predicate { $0.personID == id && $0.day >= start && $0.day < end },
                sortBy: [SortDescriptor(\.day), SortDescriptor(\.order)]))
    }

    /// Removes `person`'s quizzes, with the person.
    func removeQuizzes(of person: Person) throws {
        let id = person.id
        try context.delete(model: QuizDay.self, where: #Predicate { $0.personID == id })
        try context.delete(model: QuizAnswer.self, where: #Predicate { $0.personID == id })
    }
}
