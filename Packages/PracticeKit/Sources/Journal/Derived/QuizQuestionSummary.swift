import Foundation
import PracticeVocabulary
import SwiftData

/// A person's latest answer to one quiz question, over their ended quiz
/// days: its day, its place in that day's quiz and how it went, so the
/// planner reads a row a question instead of every answer. Derived by
/// ``QuizStandingsFold``; written only by `rederiveQuiz`, its columns set
/// only by ``apply(_:)``.
@Model
public final class QuizQuestionSummary {
    #Index<QuizQuestionSummary>([\.person, \.questionID])

    /// Whose answer it is.
    public private(set) var person: Person
    /// The question's id in the bank.
    public private(set) var questionID: String
    /// The quiz's day, as a ``DayNumber`` raw value.
    public private(set) var dayValue = 0
    /// Its place in that day's quiz.
    public private(set) var order = 0
    /// How it went, as a ``QuizOutcome`` raw value.
    public private(set) var outcomeValue = QuizOutcome.unanswered.rawValue

    /// `person`'s `latest` answer to `questionID`.
    init(_ latest: QuizLatestAnswer, to questionID: String, for person: Person) {
        self.person = person
        self.questionID = questionID
        apply(latest)
    }

    /// The answer it keeps; an outcome no build names read as left.
    public var latest: QuizLatestAnswer {
        QuizLatestAnswer(
            day: DayNumber(kept: dayValue), order: order,
            outcome: QuizOutcome(rawValue: outcomeValue) ?? .unanswered)
    }

    /// Keeps `latest`, the fold's, leaving the row unchanged when it holds
    /// it already.
    func apply(_ latest: QuizLatestAnswer) {
        guard
            latest.day.rawValue != dayValue || latest.order != order
                || latest.outcome.rawValue != outcomeValue
        else { return }
        dayValue = latest.day.rawValue
        order = latest.order
        outcomeValue = latest.outcome.rawValue
    }
}
