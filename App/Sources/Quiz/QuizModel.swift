import Foundation
import Journal
import Library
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
    @ObservationIgnored private let problems: LibraryProblems
    @ObservationIgnored private let sounds: QuizSounds
    /// Whose quizzes show: work for someone else leaves them as they are.
    @ObservationIgnored private var shown = PersonShown()
    @ObservationIgnored private var planner: QuizPlanner?
    @ObservationIgnored private var slots: [QuizSlot] = []
    @ObservationIgnored private var quizDay: QuizDay?
    @ObservationIgnored private var shownAt = Date.now
    /// When the current question's sound last played, if it has one.
    @ObservationIgnored private var lastPlayedAt: Date?
    @ObservationIgnored let calendar = Calendar.current

    init(journal: Journal?, problems: LibraryProblems, silent: Bool) {
        self.journal = journal
        self.problems = problems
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
    func refresh(for person: Person?) {
        guard person?.id != shown.person?.id || phase != .asking else { return }
        shown.person = person
        planner = nil
        quizDay = nil
        asked = []
        phase = .ready
        guard let journal, let person else { return }
        let personID = person.id
        problems.attempt(.notSaved("the end of an unfinished quiz", of: personID)) { [calendar] in
            try journal.endUnfinishedQuizzes(for: person, before: .now, calendar: calendar)
        }
        problems.attempt(.notRead("your quizzes")) { [self] in
            // A quiz started since shows its own questions.
            guard shown.shows(person), phase != .asking else { return }
            try load(for: person, from: journal, now: .now)
        }
    }

    /// Reads `person`'s ratings, and today's results if the quiz was taken.
    private func load(for person: Person, from journal: Journal, now: Date) throws {
        history = try QuizRecords.all(in: journal, for: person)
        let today = calendar.startOfDay(for: now)
        startingStandings = QuizRating.standings(from: history.filter { $0.day < today })
        standings = QuizRating.standings(from: history)
        if try journal.quizDay(for: person, on: now, calendar: calendar) != nil {
            asked = try todaysQuestions(
                in: DateInterval(start: today, duration: 86_400), of: person, from: journal)
            phase = .done
        } else {
            phase = .ready
        }
    }

    /// Starts today's quiz, which uses up the day.
    func start() {
        guard phase == .ready, let journal, let person = shown.person else { return }
        problems.attempt(.couldNot("start today's quiz")) { [self] in
            guard phase == .ready, shown.shows(person) else { return }
            try begin(for: person, in: journal, at: .now)
        }
    }

    /// Reads `person`'s quizzes afresh and, if today's hasn't been taken,
    /// starts it. Starting is the last step, so a failure before it leaves
    /// the day unused.
    private func begin(for person: Person, in journal: Journal, at now: Date) throws {
        try load(for: person, from: journal, now: now)
        let learned = Set(try journal.cardReviews(for: person).filter { $0.value.box >= 2 }.keys)
        guard phase == .ready,
            let quiz = try journal.startQuiz(for: person, at: now, calendar: calendar)
        else { return }
        quizDay = quiz
        var planner = QuizPlanner(
            bank: Self.questions, history: history, learnedCards: learned, today: quiz.day,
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
        lastPlayedAt = nil
        replay(now: now)
    }

    /// Answers the current question with choice `index`.
    func answer(_ index: Int, now: Date = .now) {
        guard var question = current, question.outcome == nil,
            question.item.choices.indices.contains(index)
        else { return }
        let right = index == question.item.answerIndex
        question.choice = index
        question.outcome = right ? .right : .wrong
        question.seconds = secondsToAnswer(at: now)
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
            question.seconds = secondsToAnswer(at: now)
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
        if let journal, let quizDay {
            problems.attempt(.notSaved("the end of today's quiz")) {
                try journal.endQuiz(quizDay, early: early, at: now)
            }
        }
        if let journal, let person = shown.person {
            problems.attempt(.notRead("your quizzes")) { [self] in
                guard shown.shows(person) else { return }
                history = try QuizRecords.all(in: journal, for: person)
            }
        }
        phase = .done
    }

    /// Plays the current question's sound again, if it has one; its time
    /// to answer counts from now.
    func replay(now: Date = .now) {
        guard let question = current, case .sound(let sound) = question.item.question.presentation
        else { return }
        lastPlayedAt = now
        sounds.play(sound, root: question.root)
    }

    /// Plays what the current question sets its answer beside, if it has
    /// a contrast to hear.
    func playContrast() {
        guard let question = current, let contrast = question.item.question.contrast else { return }
        sounds.play(contrast.sound, root: question.root)
    }

    /// The current question's time to answer by `now`.
    private func secondsToAnswer(at now: Date) -> Double {
        QuizScoring.secondsToAnswer(shownAt: shownAt, lastPlayedAt: lastPlayedAt, answeredAt: now)
    }

    // MARK: The journal

    private func keep(_ question: Asked) {
        guard let journal, let person = shown.person, let quizDay else { return }
        let asked = question.item.question
        let (personID, day, order) = (person.id, quizDay.day, question.order)
        let outcome = (question.outcome ?? .unanswered).rawValue
        let choice = question.choice.map { question.item.choices[$0] } ?? ""
        let seconds = question.seconds
        problems.attempt(.notSaved("your answer")) {
            try journal.record(
                QuizAnswer(
                    personID: personID, day: day, order: order, questionID: asked.id,
                    topic: asked.topic.rawValue, rank: asked.rank.rawValue, outcome: outcome,
                    choice: choice, seconds: seconds))
        }
    }

    /// Moves the matching flash card's box, as answering it in Cards would.
    private func reviewCard(of question: QuizQuestion, right: Bool) {
        guard let journal, let person = shown.person, let card = question.cardID else { return }
        let date = Date.now
        problems.attempt(.notSaved("the flash card's review")) {
            let review = try journal.cardReviews(for: person)[card]
            let standing = review.map { Leitner.Standing(box: $0.box, reviewed: $0.reviewedAt) }
            let box = Leitner.box(after: standing, wasRight: right, now: date)
            try journal.review(card: card, wasRight: right, box: box, for: person, at: date)
        }
    }

    /// Today's questions as answered, for the results after a relaunch.
    private func todaysQuestions(
        in day: DateInterval, of person: Person, from journal: Journal
    ) throws -> [Asked] {
        try journal.quizAnswers(for: person, in: day).compactMap { answer in
            guard let question = Self.bank[answer.questionID] else { return nil }
            let choices = question.fixedChoices ?? Array(question.choices)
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

/// Quizzes for previews: silent, on an in-memory journal.
extension QuizModel {
    /// Before today's quiz, after `pastDays` days of quizzes (none for a
    /// person's first), and the person it is for.
    static func preview(pastDays: Int = 0) -> (model: QuizModel, person: Person?) {
        let library = PreviewLibrary.empty()
        if let journal = library.journal, let person = library.person {
            library.problems.attempt(.notSaved("the preview's past quizzes")) {
                try QuizModel.recordPastQuizzes(pastDays, in: journal, for: person)
            }
        }
        let model = QuizModel(journal: library.journal, problems: library.problems, silent: true)
        model.refresh(for: library.person)
        return (model, library.person)
    }

    /// Answers the question showing with its right choice, `seconds`
    /// after it showed.
    func previewAnswerRight(after seconds: Double = 8) {
        guard let asked = current else { return }
        answer(asked.item.answerIndex, now: shownAt.addingTimeInterval(seconds))
    }

    /// Answers the question showing with the choice after the right one,
    /// `seconds` after it showed.
    func previewAnswerWrong(after seconds: Double = 12) {
        guard let asked = current else { return }
        answer(
            (asked.item.answerIndex + 1) % max(asked.item.choices.count, 1),
            now: shownAt.addingTimeInterval(seconds))
    }

    /// Answers the rest of today's quiz, every third question wrong, taking
    /// 6 to 18 seconds over each and 2 more to read its answer.
    func previewFinish() {
        for _ in 0..<QuizPlanner.length {
            guard let asked = current else { return }
            let seconds = 6 + Double(asked.order % 5) * 3
            if asked.order % 3 == 2 {
                previewAnswerWrong(after: seconds)
            } else {
                previewAnswerRight(after: seconds)
            }
            next(now: shownAt.addingTimeInterval(seconds + 2))
        }
    }

    /// A quiz on each of the `days` days before today, most answers right.
    private static func recordPastQuizzes(
        _ days: Int, in journal: Journal, for person: Person
    ) throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let byTopic = Dictionary(grouping: QuizBank.all, by: \.topic)
        for daysAgo in stride(from: days, to: 0, by: -1) {
            guard let evening = calendar.date(byAdding: .hour, value: 19 - 24 * daysAgo, to: today),
                let quiz = try journal.startQuiz(for: person, at: evening)
            else { continue }
            for order in 0..<QuizPlanner.length {
                let topic = QuizTopic.allCases[order % QuizTopic.allCases.count]
                guard let questions = byTopic[topic], !questions.isEmpty else { continue }
                let question = questions[(daysAgo * 3 + order) % questions.count]
                let right = (order + daysAgo) % 4 != 0
                try journal.record(
                    QuizAnswer(
                        personID: person.id, day: quiz.day, order: order,
                        questionID: question.id, topic: topic.rawValue,
                        rank: question.rank.rawValue,
                        outcome: (right ? QuizOutcome.right : .wrong).rawValue,
                        choice: right ? question.answer : question.choices.last ?? "",
                        seconds: 6 + Double(order % 5) * 3))
            }
            try journal.endQuiz(quiz, early: false, at: evening.addingTimeInterval(240))
        }
    }
}

extension QuizModel {
    /// The questions a quiz is drawn from: under UI test, chord boxes or
    /// chord shapes on the neck only when the test asks, since a day's quiz
    /// shows one only now and then.
    fileprivate static var questions: [QuizQuestion] {
        #if DEBUG
            if UITestLibrary.quizShowsChordBoxes {
                return QuizBank.all.filter {
                    if case .chordDiagram = $0.presentation { true } else { false }
                }
            }
            if UITestLibrary.quizShowsMutedChordsOnTheNeck {
                return QuizBank.all.filter {
                    guard case .chordOnNeck(let chord) = $0.presentation else { return false }
                    return !chord.voicing.mutedStrings.isEmpty
                }
            }
        #endif
        return QuizBank.all
    }
}
