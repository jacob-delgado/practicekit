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
    enum Phase {
        /// Today's quiz hasn't been started.
        case ready
        /// Under way, kept in the journal as `day`.
        case asking(QuizRun, day: QuizDay)
        /// Done for today: the results show.
        case done(QuizResult)
    }

    private(set) var phase = Phase.ready
    /// Each topic's rating while no quiz is under way: as last read, or as
    /// today's quiz left it. Under way, the run holds them.
    private var standingsOutsideAQuiz: [QuizTopic: QuizStanding] = [:]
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
    @ObservationIgnored private let problems: PersonsProblems
    @ObservationIgnored private let sounds: QuizSounds
    /// Whose quizzes show: work for someone else leaves them as they are.
    @ObservationIgnored private var shown = PersonShown()
    @ObservationIgnored let calendar = Calendar.current

    init(journal: Journal?, problems: PersonsProblems, silent: Bool) {
        self.journal = journal
        self.problems = problems
        sounds = QuizSounds(silent: silent)
        // Build the bank off the main thread now, not when the row opens.
        Task.detached(priority: .utility) { _ = QuizBank.all.count }
    }

    /// Each topic's rating now: the run's while a quiz is under way.
    var standings: [QuizTopic: QuizStanding] {
        if case .asking(let run, _) = phase { run.standings } else { standingsOutsideAQuiz }
    }

    /// The question showing now, while the quiz is under way.
    var current: QuizRun.Asked? {
        if case .asking(let run, _) = phase { run.current } else { nil }
    }

    /// Whether today's quiz is under way.
    private var isAsking: Bool {
        if case .asking = phase { true } else { false }
    }

    // MARK: The day

    /// Loads `person`'s quizzes: today's results if taken, else ready.
    /// Another person's ratings and answers are put away before the read,
    /// so a failure never shows theirs as this person's.
    func refresh(for person: Person?) {
        guard person?.id != shown.person?.id || !isAsking else { return }
        if person?.id != shown.person?.id {
            history = []
            startingStandings = [:]
            standingsOutsideAQuiz = [:]
        }
        shown.person = person
        phase = .ready
        guard let journal, let person else { return }
        let personID = person.id
        problems.attempt(.notSaved("the end of an unfinished quiz", of: personID)) { [calendar] in
            try journal.endUnfinishedQuizzes(for: person, before: .now, calendar: calendar)
        }
        problems.attempt(.notRead("your quizzes")) { [self] in
            // A quiz started since shows its own questions.
            guard shown.shows(person), !isAsking else { return }
            try load(for: person, from: journal, now: .now)
        }
    }

    /// Reads `person`'s ratings, and today's results if the quiz was taken.
    private func load(for person: Person, from journal: Journal, now: Date) throws {
        history = try QuizRecords.all(in: journal, for: person)
        let today = calendar.startOfDay(for: now)
        startingStandings = QuizRating.standings(from: history.filter { $0.day < today })
        standingsOutsideAQuiz = QuizRating.standings(from: history)
        if try journal.quizDay(for: person, on: now, calendar: calendar) != nil {
            phase = .done(
                QuizResult(
                    asked: try todaysQuestions(
                        in: DateInterval(start: today, duration: 86_400), of: person,
                        from: journal)))
        } else {
            phase = .ready
        }
    }

    /// Starts today's quiz, which uses up the day.
    func start() {
        guard case .ready = phase, let journal, let person = shown.person else { return }
        problems.attempt(.couldNot("start today's quiz")) { [self] in
            guard case .ready = phase, shown.shows(person) else { return }
            try begin(for: person, in: journal, at: .now)
        }
    }

    /// Reads `person`'s quizzes afresh and, if today's hasn't been taken,
    /// starts it. Starting is the last step, so a failure before it leaves
    /// the day unused.
    private func begin(for person: Person, in journal: Journal, at now: Date) throws {
        try load(for: person, from: journal, now: now)
        let learned = Set(try journal.cardReviews(for: person).filter { $0.value.box >= 2 }.keys)
        guard case .ready = phase,
            let quiz = try journal.startQuiz(for: person, at: now, calendar: calendar)
        else { return }
        let planner = QuizPlanner(
            bank: Self.questions, history: history, learnedCards: learned, today: quiz.day,
            seed: QuizRandom.seed(day: quiz.day, person: person.id))
        guard
            let run = QuizRun.start(
                planner: planner, standings: standingsOutsideAQuiz, at: now,
                root: QuizSounds.randomRoot())
        else { return }
        phase = .asking(run, day: quiz)
        replay(now: now)
    }

    /// Answers the current question with choice `index`.
    func answer(_ index: Int, now: Date = .now) {
        guard case .asking(var run, let quiz) = phase else { return }
        do {
            let question = try run.answer(index, at: now)
            phase = .asking(run, day: quiz)
            sounds.stop()
            keep(question, of: quiz)
            reviewCard(of: question.item.question, right: question.outcome == .right)
        } catch {
            Self.nothingToDo(error)
        }
    }

    /// On to the next question, or the results after the last.
    func next(now: Date = .now) {
        guard case .asking(var run, let quiz) = phase else { return }
        do {
            switch try run.next(at: now, root: QuizSounds.randomRoot()) {
            case .asking:
                phase = .asking(run, day: quiz)
                replay(now: now)
            case .over:
                finish(run, of: quiz, early: false, now: now)
            }
        } catch {
            Self.nothingToDo(error)
        }
    }

    /// What a refused answer or Next needs: none can come from the person,
    /// as the choices, keyed 1 to 4 or T and F, are the question's own and
    /// show only while it waits, and Next only once it is answered. So one
    /// is a mistake; naming every case makes a new refusal a compile error.
    private static func nothingToDo(_ refusal: QuizRun.Refusal) {
        switch refusal {
        case .answered, .notAnswered, .noSuchChoice:
            Mistake.report(
                "The Daily Quiz refused what its question's buttons rule out: \(refusal)")
        }
    }

    /// Ends the quiz for the day if it is under way: leaving the row, the
    /// app, or the window. What wasn't answered counts as wrong.
    func leave(now: Date = .now) {
        guard case .asking(var run, let quiz) = phase else { return }
        sounds.stop()
        for question in run.leave(at: now) { keep(question, of: quiz) }
        finish(run, of: quiz, early: true, now: now)
    }

    /// Ends `run`, kept in the journal as `quiz`, at `now`: its results show.
    private func finish(_ run: QuizRun, of quiz: QuizDay, early: Bool, now: Date) {
        if let journal {
            problems.attempt(.notSaved("the end of today's quiz")) {
                try journal.endQuiz(quiz, early: early, at: now)
            }
        }
        if let journal, let person = shown.person {
            problems.attempt(.notRead("your quizzes")) { [self] in
                guard shown.shows(person) else { return }
                history = try QuizRecords.all(in: journal, for: person)
            }
        }
        standingsOutsideAQuiz = run.standings
        phase = .done(QuizResult(asked: run.asked))
    }

    /// Plays the current question's sound again, if it has one; its time
    /// to answer counts from now.
    func replay(now: Date = .now) {
        guard case .asking(var run, let quiz) = phase,
            case .sound(let sound) = run.current.item.question.presentation
        else { return }
        run.played(at: now)
        phase = .asking(run, day: quiz)
        sounds.play(sound, root: run.current.root)
    }

    /// Plays what the current question sets its answer beside, if it has
    /// a contrast to hear.
    func playContrast() {
        guard let question = current, let contrast = question.item.question.contrast else { return }
        sounds.play(contrast.sound, root: question.root)
    }

    // MARK: The journal

    /// Keeps `question` of today's quiz, `quiz`, in the journal, once
    /// answered or left.
    private func keep(_ question: QuizRun.Asked, of quiz: QuizDay) {
        guard let journal, let person = shown.person, let outcome = question.outcome?.rawValue
        else { return }
        let asked = question.item.question
        let (personID, day, order) = (person.id, quiz.day, question.order)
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
    ) throws -> [QuizRun.Asked] {
        try journal.quizAnswers(for: person, in: day).compactMap { answer in
            guard let question = Self.bank[answer.questionID] else { return nil }
            let choices = question.fixedChoices ?? Array(question.choices)
            let item = QuizItem(
                question: question, choices: choices,
                answerIndex: choices.firstIndex(of: question.answer) ?? 0, isReview: false)
            let choice = choices.firstIndex(of: answer.choice)
            let answered: QuizRun.Asked.Answer =
                switch QuizOutcome(rawValue: answer.outcome) {
                case .right: .answered(choice: choice, right: true, seconds: answer.seconds)
                case .wrong: .answered(choice: choice, right: false, seconds: answer.seconds)
                // One a newer version names counts as unanswered, as the
                // score does.
                case .unanswered, nil: .left(seconds: answer.seconds)
                }
            return QuizRun.Asked(order: answer.order, item: item, root: 0, answer: answered)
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
        let model = QuizModel(
            journal: library.journal, problems: library.problems.owned(by: nil), silent: true)
        model.refresh(for: library.person)
        return (model, library.person)
    }

    /// Answers the question showing with its right choice, `seconds`
    /// after it showed.
    func previewAnswerRight(after seconds: Double = 8) {
        guard case .asking(let run, _) = phase else { return }
        answer(run.current.item.answerIndex, now: run.shownAt.addingTimeInterval(seconds))
    }

    /// Answers the question showing with the choice after the right one,
    /// `seconds` after it showed.
    func previewAnswerWrong(after seconds: Double = 12) {
        guard case .asking(let run, _) = phase else { return }
        let item = run.current.item
        answer(
            (item.answerIndex + 1) % max(item.choices.count, 1),
            now: run.shownAt.addingTimeInterval(seconds))
    }

    /// Answers the rest of today's quiz, every third question wrong, taking
    /// 6 to 18 seconds over each and 2 more to read its answer.
    func previewFinish() {
        for _ in 0..<QuizPlanner.length {
            guard case .asking(let run, _) = phase else { return }
            let seconds = 6 + Double(run.current.order % 5) * 3
            if run.current.order % 3 == 2 {
                previewAnswerWrong(after: seconds)
            } else {
                previewAnswerRight(after: seconds)
            }
            next(now: run.shownAt.addingTimeInterval(seconds + 2))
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
