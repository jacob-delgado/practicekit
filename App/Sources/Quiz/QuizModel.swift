import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary
import Quiz
import Tuner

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
    /// What the results and charts show, read once when the answers
    /// change rather than on every redraw (by ``summarize(_:now:)``).
    private(set) var summary = QuizSummary()
    /// The scores of the days before those ``summary`` was read from,
    /// for the streak, read after it: a decade of them read with the
    /// open held the main actor past the bar.
    @ObservationIgnored private var earlierScores = QuizStreakCount.unread
    /// The read of those days under way, stopped as the model goes.
    @ObservationIgnored private var earlierRead: Task<Void, Never>?
    /// The scores of the days ``summary`` was read from, by day.
    @ObservationIgnored private var recentScores: [DayNumber: Int] = [:]

    @ObservationIgnored private let journal: Journal
    @ObservationIgnored private let problems: PersonProblems
    @ObservationIgnored private let sounds: QuizSounds
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?
    @ObservationIgnored let calendar = Calendar.current

    init(
        for person: Person?, journal: Journal, problems: PersonProblems, silent: Bool,
        pitchOfA: @escaping @MainActor () -> PitchOfA
    ) {
        self.person = person
        self.journal = journal
        self.problems = problems
        sounds = QuizSounds(silent: silent, pitchOfA: pitchOfA)
        // Build the bank off the main thread now, not when the row opens.
        Task.detached(priority: .utility) { _ = QuizBank.all.count }
    }

    isolated deinit {
        earlierRead?.cancel()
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

    /// Loads the person's quizzes: today's results if taken, else ready.
    /// A quiz under way stays as it is.
    func refresh() {
        guard !isAsking else { return }
        phase = .ready
        guard let person else { return }
        let (personID, journal) = (person.id, journal)
        problems.attempt(.notSaved("the end of an unfinished quiz", of: personID)) { [calendar] in
            try journal.endUnfinishedQuizzes(for: person, before: .now, calendar: calendar)
        }
        problems.attempt(.notRead("your quizzes")) { [self] in
            // A quiz started since shows its own questions.
            guard !isAsking else { return }
            try load(for: person, from: journal, now: .now)
        }
    }

    /// Reads `person`'s ratings, and today's results if the quiz was taken.
    private func load(for person: Person, from journal: Journal, now: Date) throws {
        let today = calendar.startOfDay(for: now)
        standingsOutsideAQuiz = try summarize(person, now: now).now
        startingStandings = try journal.quizStandings(
            of: person, endingBefore: DayNumber(today, in: calendar))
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
        guard case .ready = phase, let person else { return }
        problems.attempt(.couldNot("start today's quiz")) { [self] in
            guard case .ready = phase else { return }
            try begin(for: person, in: journal, at: .now)
        }
    }

    /// Reads `person`'s quizzes afresh and, if today's hasn't been taken,
    /// starts it. Starting is the last step, so a failure before it leaves
    /// the day unused.
    private func begin(for person: Person, in journal: Journal, at now: Date) throws {
        try load(for: person, from: journal, now: now)
        let learned = Set(try journal.cardBoxes(for: person).filter { $0.value >= 2 }.keys)
        let memory = try QuizRecords.memory(in: journal, for: person)
        guard case .ready = phase,
            let quiz = try journal.startQuiz(for: person, at: now, calendar: calendar)
        else { return }
        let today = quiz.day.start(in: calendar)
        let planner = QuizPlanner(
            bank: Self.questions, memory: memory, learnedCards: learned, today: today,
            seed: QuizRandom.seed(day: today, person: person.id))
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

    /// Stops any sound a question plays.
    func stopSounds() {
        sounds.stop()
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
        problems.attempt(.notSaved("the end of today's quiz")) { [journal] in
            do {
                try journal.endQuiz(quiz, early: early, at: now)
            } catch Journal.Failure.quizEnded {
                // Another window ended it as left from the day before, as
                // midnight passed while this one asked it: it stays as
                // that ended it, with every answer given since.
            }
        }
        if let person {
            problems.attempt(.notRead("your quizzes")) { [self] in
                try summarize(person, now: now)
            }
        }
        standingsOutsideAQuiz = run.standings
        phase = .done(QuizResult(asked: run.asked))
    }

    /// Reads `person`'s last 30 days and rating charts as of `now` into
    /// ``summary``: the days' scores and the standings at their ends as
    /// the journal keeps them, and only the 30 days' answers, for their
    /// points and time; and counts the streak, from the days before the
    /// 30 too (``countStreak(of:before:today:)``). Returns the sums read.
    @discardableResult
    private func summarize(_ person: Person, now: Date) throws -> QuizSums {
        let start =
            calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now)) ?? now
        let first = DayNumber(start, in: calendar)
        let sums = try journal.quizSums(of: person, from: first)
        let recent = try QuizRecords.answers(
            in: journal, for: person, during: DateInterval(start: start, end: .distantFuture))
        summary = QuizSummary(sums, recentAnswers: recent, calendar: calendar)
        recentScores = QuizStreakCount.scores(sums.days.map { ($0.day, $0.right) })
        countStreak(of: person, from: first, today: DayNumber(now, in: calendar))
        return sums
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
        guard let outcome = question.outcome else { return }
        let asked = question.item.question
        let answer = QuizDay.Answer(
            order: question.order, questionID: asked.id, topic: asked.topic.rawValue,
            rank: asked.rank.rawValue, outcome: outcome,
            choice: question.choice.map { question.item.choices[$0] } ?? "",
            seconds: question.seconds)
        problems.attempt(.notSaved("your answer")) { [journal] in
            try journal.record(answer, in: quiz)
        }
    }

    /// Moves the matching flash card's box, as answering it in Cards would.
    private func reviewCard(of question: QuizQuestion, right: Bool) {
        guard let person, let card = question.cardID else { return }
        let date = Date.now
        problems.attempt(.notSaved("the flash card's review")) { [journal] in
            let standing = try journal.cardStandings(
                for: person, answeredSince: Leitner.lookBack(from: date)
            )[card].map { Leitner.Standing(box: $0.box, reviewed: $0.lastAnsweredAt) }
            let box = Leitner.box(after: standing, wasRight: right, now: date)
            try journal.review(card: card, wasRight: right, box: box, for: person, at: date)
        }
    }

    /// Today's questions as answered, for the results after a relaunch.
    private func todaysQuestions(
        in day: DateInterval, of person: Person, from journal: Journal
    ) throws -> [QuizRun.Asked] {
        let answers = try journal.quizAnswers(for: person, in: day, calendar: calendar)
        return answers.map(\.answer).compactMap { answer in
            guard let question = Self.bank[answer.questionID] else { return nil }
            let choices = question.fixedChoices ?? Array(question.choices)
            let item = QuizItem(
                question: question, choices: choices,
                answerIndex: choices.firstIndex(of: question.answer) ?? 0, isReview: false)
            let choice = choices.firstIndex(of: answer.choice)
            let answered: QuizRun.Asked.Answer =
                switch answer.outcome {
                case .right: .answered(choice: choice, right: true, seconds: answer.seconds)
                case .wrong: .answered(choice: choice, right: false, seconds: answer.seconds)
                case .unanswered: .left(seconds: answer.seconds)
                }
            return QuizRun.Asked(order: answer.order, item: item, root: 0, answer: answered)
        }
    }

    /// Every question by its id.
    static let bank = Dictionary(
        QuizBank.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
}

/// The streak, which counts the days before the 30 the open reads too,
/// read after it (``QuizStreakCount``).
extension QuizModel {
    /// Shows `person`'s streak as of `today` in ``summary``, the 30 days
    /// read from `first` on: counted at once when the days before were
    /// read, else nothing till a read of them ends.
    private func countStreak(of person: Person, from first: DayNumber, today: DayNumber) {
        if earlierScores.needsReading(before: first) {
            readEarlierScores(of: person, before: first)
        }
        summary.streak = earlierScores.shown(recent: recentScores, from: first, today: today)
    }

    /// Reads the scores of `person`'s days before `first`, a span of days
    /// a turn, in place of a read under way, then counts the streak.
    private func readEarlierScores(of person: Person, before first: DayNumber) {
        earlierRead?.cancel()
        earlierScores = .reading(before: first)
        earlierRead = Task { [weak self, journal, problems] in
            let readAgain: @MainActor () -> Void = { [weak self] in self?.refresh() }
            let isRead = await problems.attempt(.notRead("your quiz streak"), beginAgain: readAgain)
            {
                do {
                    let scores = try await journal.quizScores(of: person, before: first)
                    self?.counted(scores, before: first)
                } catch is CancellationError {
                    // A newer read took over, the quiz closed, or the
                    // person's removal began: nothing shown changes.
                }
            }
            if !isRead { self?.notCounted(before: first) }
        }
    }

    /// Counts the streak from `scores`, of the days before `first`, as
    /// read.
    private func counted(_ scores: [QuizDayScore], before first: DayNumber) {
        do {
            earlierScores = try earlierScores.read(
                QuizStreakCount.scores(scores.map { ($0.day, $0.right) }), before: first)
        } catch {
            // A newer read took over, and shows the streak once it ends.
            return
        }
        summary.streak = earlierScores.shown(
            recent: recentScores, from: first, today: DayNumber(.now, in: calendar))
    }

    /// Says the streak couldn't be counted, the read of the days before
    /// `first` having failed; the next summary reads them again.
    private func notCounted(before first: DayNumber) {
        do {
            earlierScores = try earlierScores.failed(before: first)
        } catch {
            // A newer read took over, and shows the streak once it ends.
            return
        }
        summary.streak = .unavailable
    }
}

/// Quizzes for previews: silent, on an in-memory journal.
extension QuizModel {
    /// Before today's quiz, after `pastDays` days of quizzes (none for a
    /// person's first), and the person it is for.
    static func preview(pastDays: Int = 0) -> (model: QuizModel, person: Person?) {
        let library = PreviewLibrary.empty()
        let journal = library.journal
        if let person = library.person {
            library.problems.attempt(.notSaved("the preview's past quizzes")) {
                try QuizModel.recordPastQuizzes(pastDays, in: journal, for: person)
            }
        }
        let model = QuizModel(
            for: library.person, journal: library.journal,
            problems: library.problems.owned(by: nil), silent: true, pitchOfA: { .standard })
        model.refresh()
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
                    QuizDay.Answer(
                        order: order, questionID: question.id, topic: topic.rawValue,
                        rank: question.rank.rawValue, outcome: right ? .right : .wrong,
                        choice: right ? question.answer : question.choices.last ?? "",
                        seconds: 6 + Double(order % 5) * 3),
                    in: quiz)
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
