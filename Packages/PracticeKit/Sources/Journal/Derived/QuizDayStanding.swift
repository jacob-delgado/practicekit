import Foundation
import PracticeVocabulary
import SwiftData

/// One topic's standing at the end of one ended quiz day: its rating, how
/// many of its questions were answered and missed so far, and the best
/// rank reached. Derived from the person's answers by
/// ``QuizStandingsFold``; written only by `rederiveQuiz`: its columns are
/// set only by ``apply(_:misses:)``, so a screen reads a few of these
/// instead of every answer. It goes with its quiz day.
@Model
public final class QuizDayStanding {
    /// The quiz day it ends.
    public private(set) var quizDay: QuizDay
    /// The topic, as a ``QuizTopic`` raw value.
    private(set) var topicValue: String
    /// The topic's rating after the day's answers.
    public private(set) var rating = QuizStanding.start.rating
    /// The topic's questions answered so far.
    public private(set) var answered = 0
    /// The best rank the rating has reached so far, as a ``QuizRank`` raw
    /// value.
    public private(set) var best = QuizStanding.start.best.rawValue
    /// The topic's answers that weren't right so far: wrong or left.
    public private(set) var misses = 0

    /// `topic`'s `standing` and `misses` at the end of `quizDay`.
    init(
        _ standing: QuizStanding, misses: Int, of topic: QuizTopic, endingDay quizDay: QuizDay
    ) {
        self.quizDay = quizDay
        topicValue = topic.rawValue
        apply(standing, misses: misses)
    }

    /// The topic; nil for one this build doesn't name.
    public var topic: QuizTopic? { QuizTopic(rawValue: topicValue) }

    /// The standing it keeps.
    public var standing: QuizStanding {
        QuizStanding(
            rating: rating, answered: answered, best: QuizRank(rawValue: best) ?? .beginner)
    }

    /// Keeps `standing` and `misses`, the fold's, leaving the row
    /// unchanged when it holds them already, so a recompute that finds
    /// nothing new changes nothing. Compared as stored: a best rank this
    /// build doesn't name reads as the first, but is written afresh.
    func apply(_ standing: QuizStanding, misses: Int) {
        let held =
            standing.rating == rating && standing.answered == answered
            && standing.best.rawValue == best && misses == self.misses
        guard !held else { return }
        rating = standing.rating
        answered = standing.answered
        best = standing.best.rawValue
        self.misses = misses
    }
}
