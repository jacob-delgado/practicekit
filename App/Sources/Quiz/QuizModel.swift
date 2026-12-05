import Foundation
import Journal
import Observation
import Practice
import Quiz

/// The Daily Quiz: ten questions once a day, each chosen as it is reached
/// near the topic's rating, so it gets harder after a right answer and
/// easier after a miss. Leaving the quiz ends it for the day.
@MainActor
@Observable
final class QuizModel {
    enum Phase: Equatable {
        /// Today's quiz hasn't been started.
        case ready
        /// Under way.
        case asking
        /// Done for today: the results show.
        case done
    }

    /// A question as put today, and how it went.
    struct Asked: Identifiable, Equatable {
        let order: Int
        let item: QuizItem
        /// The ear-training root, kept for replays.
        let root: Int
        var choice: Int?
        var outcome: QuizOutcome?
        var seconds: Double = 0
        var id: Int { order }
    }

    private(set) var phase: Phase = .ready
    /// Today's questions so far, in order.
    private(set) var asked: [Asked] = []
    /// Each topic's rating now.
    private(set) var standings: [QuizTopic: QuizStanding] = [:]
    /// Each topic's rating before today's quiz, for today's change.
    private(set) var startingStandings: [QuizTopic: QuizStanding] = [:]
    /// Every answer before today and today's.
    private(set) var history: [QuizAnswerRecord] = [] {
        didSet { summarize() }
    }
    /// What the results and charts show, worked out once when the answers
    /// change rather than on every redraw (by ``summarize(now:)``).
    var summary = QuizSummary()

    @ObservationIgnored private let journal: Journal?
    @ObservationIgnored private let sounds: QuizSounds
    @ObservationIgnored private var person: Person?
    @ObservationIgnored private var planner: QuizPlanner?
    @ObservationIgnored private var slots: [QuizSlot] = []
    @ObservationIgnored private var quizDay: QuizDay?
    @ObservationIgnored private var shownAt = Date.now
    @ObservationIgnored let calendar = Calendar.current

    init(journal: Journal?, silent: Bool) {
        self.journal = journal
        sounds = QuizSounds(silent: silent)
        // Build the bank off the main thread now, not when the row opens.
        Task.detached(priority: .utility) { _ = QuizBank.all.count }
    }

    /// The question showing now, while the quiz is under way.
    var current: Asked? { phase == .asking ? asked.last : nil }

    /// Whether the current question was answered and its explanation shows.
    var isShowingAnswer: Bool { current?.outcome != nil }

    // MARK: The day

    /// Loads `person`'s quizzes: today's results if taken, else ready.
    func refresh(for person: Person?, now: Date = .now) {
        guard person?.id != self.person?.id || phase != .asking else { return }
        self.person = person
        planner = nil
        quizDay = nil
        asked = []
        guard let journal, let person else {
            phase = .ready
            return
        }
        try? journal.endUnfinishedQuizzes(for: person, before: now, calendar: calendar)
        history = records(journal, person)
        let today = calendar.startOfDay(for: now)
        startingStandings = QuizRating.standings(from: history.filter { $0.day < today })
        standings = QuizRating.standings(from: history)
        if (try? journal.quizDay(for: person, on: now, calendar: calendar)) != nil {
            asked = todaysQuestions(today)
            phase = .done
        } else {
            phase = .ready
        }
    }

    /// Starts today's quiz, which uses up the day.
    func start(now: Date = .now) {
        guard phase == .ready, let journal, let person,
            let quiz = try? journal.startQuiz(for: person, at: now, calendar: calendar)
        else { return }
        quizDay = quiz
        let learned = Set(
            ((try? journal.cardReviews(for: person)) ?? [:]).filter { $0.value.box >= 2 }.keys)
        var planner = QuizPlanner(
            history: history, learnedCards: learned, today: quiz.day,
            seed: QuizRandom.seed(day: quiz.day, person: person.id))
        slots = planner.slots()
        self.planner = planner
        phase = .asking
        ask(now: now)
    }

    /// Puts the next slot's question, chosen from the rating as it stands.
    private func ask(now: Date) {
        guard var planner, asked.count < slots.count else { return }
        let slot = slots[asked.count]
        let item = planner.next(for: slot, standing: standings[slot.topic] ?? .start)
        self.planner = planner
        asked.append(Asked(order: asked.count, item: item, root: QuizSounds.randomRoot()))
        shownAt = now
        replay()
    }

    /// Answers the current question with choice `index`.
    func answer(_ index: Int, now: Date = .now) {
        guard var question = current, question.outcome == nil,
            question.item.choices.indices.contains(index)
        else { return }
        let right = index == question.item.answerIndex
        question.choice = index
        question.outcome = right ? .right : .wrong
        question.seconds = now.timeIntervalSince(shownAt)
        asked[asked.count - 1] = question
        sounds.stop()
        keep(question)
        let topic = question.item.question.topic
        standings[topic] = (standings[topic] ?? .start).answering(
            question.item.question.rank, right: right)
        reviewCard(of: question.item.question, right: right)
    }

    /// On to the next question, or the results after the last.
    func next(now: Date = .now) {
        guard isShowingAnswer else { return }
        if asked.count < slots.count {
            ask(now: now)
        } else {
            finish(early: false, now: now)
        }
    }

    /// Ends the quiz for the day if it is under way: leaving the row, the
    /// app, or the window. What wasn't answered counts as wrong.
    func leave(now: Date = .now) {
        guard phase == .asking else { return }
        sounds.stop()
        if var question = current, question.outcome == nil {
            question.outcome = .unanswered
            question.seconds = now.timeIntervalSince(shownAt)
            asked[asked.count - 1] = question
            keep(question)
        }
        while var planner, asked.count < slots.count {
            let slot = slots[asked.count]
            let item = planner.next(for: slot, standing: standings[slot.topic] ?? .start)
            self.planner = planner
            let question = Asked(
                order: asked.count, item: item, root: 0, choice: nil, outcome: .unanswered)
            asked.append(question)
            keep(question)
        }
        finish(early: true, now: now)
    }

    private func finish(early: Bool, now: Date) {
        if let journal, let quizDay { try? journal.endQuiz(quizDay, early: early, at: now) }
        if let journal, let person { history = records(journal, person) }
        phase = .done
    }

    /// Plays the current question's sound again, if it has one.
    func replay() {
        guard let question = current, case .sound(let sound) = question.item.question.presentation
        else { return }
        sounds.play(sound, root: question.root)
    }

    // MARK: The journal

    private func keep(_ question: Asked) {
        guard let journal, let person, let quizDay else { return }
        let asked = question.item.question
        try? journal.record(
            QuizAnswer(
                personID: person.id, day: quizDay.day, order: question.order, questionID: asked.id,
                topic: asked.topic.rawValue, rank: asked.rank.rawValue,
                outcome: (question.outcome ?? .unanswered).rawValue,
                choice: question.choice.map { question.item.choices[$0] } ?? "",
                seconds: question.seconds))
    }

    /// Moves the matching flash card's box, as answering it in Cards would.
    private func reviewCard(of question: QuizQuestion, right: Bool) {
        guard let journal, let person, let card = question.cardID else { return }
        let reviews = (try? journal.cardReviews(for: person)) ?? [:]
        let box = Leitner.box(after: reviews[card]?.box ?? 1, wasRight: right)
        try? journal.review(card: card, wasRight: right, box: box, for: person, at: .now)
    }

    private func records(_ journal: Journal, _ person: Person) -> [QuizAnswerRecord] {
        QuizRecords.all(in: journal, for: person)
    }

    /// Today's questions as answered, for the results after a relaunch.
    private func todaysQuestions(_ today: Date) -> [Asked] {
        guard let journal, let person else { return [] }
        let day = DateInterval(start: today, duration: 86_400)
        return ((try? journal.quizAnswers(for: person, in: day)) ?? []).compactMap { answer in
            guard let question = Self.bank[answer.questionID] else { return nil }
            let choices =
                question.format == .trueFalse ? ["True", "False"] : Array(question.choices)
            let item = QuizItem(
                question: question, choices: choices,
                answerIndex: choices.firstIndex(of: question.answer) ?? 0, isReview: false)
            return Asked(
                order: answer.order, item: item, root: 0,
                choice: choices.firstIndex(of: answer.choice),
                outcome: QuizOutcome(rawValue: answer.outcome), seconds: answer.seconds)
        }
    }

    /// Every question by its id.
    static let bank = Dictionary(
        QuizBank.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
}
