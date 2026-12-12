import Foundation
import Journal
import Library
import Observation
import Practice
import Quiz

/// The journal screen: a month of practice and the days in it.
@MainActor
@Observable
final class JournalModel {
    private(set) var month: Date
    private(set) var days: [JournalDay] = []
    /// The month's Daily Quiz days, by day.
    private(set) var quizzes: [Date: QuizScoring.Day] = [:]
    private(set) var block: BlockPosition?
    /// Every week of the current block.
    private(set) var blockWeeks: [BlockWeek] = []
    /// The days still to come in each week of the block, by week number.
    private(set) var blockDaysToCome: [Int: Int] = [:]
    /// The scale worked on in each week that practiced scales, by week
    /// number, with its gate's parts passed by the week's end.
    private(set) var blockScales: [Int: GateProgress] = [:]
    /// The month's lesson days.
    private(set) var lessonDays: Set<Date> = []
    /// Whether today is a lesson day, whichever month is showing.
    private(set) var isLessonToday = false
    /// How each rated lesson went, by its day.
    private var lessonFeelings: [Date: PracticeSession.Feeling] = [:]
    /// Reviewers' comments, by the session they are about.
    private(set) var comments: [UUID: [ReportComment]] = [:]
    /// Reviewers' comments on whole days, by the start of the day.
    private(set) var dayComments: [Date: [ReportComment]] = [:]
    /// Reviewers' comments on a report's days as a whole, those days
    /// touching the month, in the order received.
    private(set) var periodComments: [PeriodComment] = []
    /// Each time the coach offered help, by session.
    private(set) var help: [UUID: [HelpEpisode]] = [:]
    /// How each session ended and what its steps were, by session.
    private(set) var details: [UUID: SessionDetails] = [:]
    var expanded: Set<Date> = []
    let rules = PracticeRules()
    private let journal: Journal?
    private let problems: LibraryProblems
    private let calendar = Calendar.current
    /// Whose practice the screen shows, as last refreshed: work for
    /// someone else leaves it as it is.
    private var shown = PersonShown()

    init(journal: Journal?, problems: LibraryProblems, now: Date = .now) {
        self.journal = journal
        self.problems = problems
        month = Calendar.current.dateInterval(of: .month, for: now)?.start ?? now
    }

    /// The month's days in calendar rows, with nil padding before the first.
    private var grid: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let leading = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
        let dates = range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: leading) + dates
    }

    /// The month's days by week, each week seven places long: nil before
    /// the first and after the last.
    var weeks: [[Date?]] {
        let days = grid + Array(repeating: nil, count: (7 - grid.count % 7) % 7)
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<$0 + 7]) }
    }

    var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// Every day with practice or a quiz, newest first.
    var entryDates: [Date] {
        Set(days.map { calendar.startOfDay(for: $0.day) } + quizzes.keys).sorted(by: >)
    }

    /// The quiz taken on `date`'s day, if any.
    func quiz(_ date: Date) -> QuizScoring.Day? { quizzes[calendar.startOfDay(for: date)] }

    func day(_ date: Date) -> JournalDay? {
        days.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    func refresh(for person: Person?) {
        shown.person = person
        guard let journal, let person, let interval = calendar.dateInterval(of: .month, for: month)
        else {
            show(MonthRead())
            return
        }
        problems.attempt(.notRead("this month's practice")) { [self] in
            guard shown.shows(person) else { return }
            try load(for: person, from: journal, in: interval, now: .now)
        }
    }

    /// Reads `person`'s month again after work for them, while the screen
    /// shows them still.
    private func refreshIfShowing(_ person: Person) {
        if shown.shows(person) { refresh(for: person) }
    }

    /// Reads `person`'s practice in the month `interval`, and their block
    /// as of `now`, and shows it once all of it is read: a read that fails
    /// halfway leaves the last whole month showing, never two mixed.
    private func load(
        for person: Person, from journal: Journal, in interval: DateInterval, now: Date
    ) throws {
        show(try read(for: person, from: journal, in: interval, now: now))
    }

    /// `person`'s practice in the month `interval`, and their block as of
    /// `now`.
    private func read(
        for person: Person, from journal: Journal, in interval: DateInterval, now: Date
    ) throws -> MonthRead {
        var read = MonthRead()
        read.days = try journal.days(for: person, in: interval)
        read.quizzes = try Dictionary(
            QuizScoring.days(from: QuizRecords.all(in: journal, for: person))
                .filter { interval.contains($0.day) }
                .map { (calendar.startOfDay(for: $0.day), $0) },
            uniquingKeysWith: { first, _ in first })
        read.lessonDays = try journal.lessonDays(for: person, in: interval)
        read.isLessonToday = try journal.lesson(on: now, for: person, calendar: calendar) != nil
        for day in read.lessonDays {
            read.lessonFeelings[day] = try journal.lesson(on: day, for: person, calendar: calendar)?
                .feeling
        }
        let received = try journal.comments(for: person)
        read.comments = Dictionary(
            grouping: received.filter { $0.sessionID != nil }, by: { $0.sessionID ?? UUID() })
        read.dayComments = Dictionary(
            grouping: received.filter { $0.sessionID == nil && $0.day != nil },
            by: { calendar.startOfDay(for: $0.day ?? .now) })
        read.periodComments = try journal.periodComments(for: person, in: interval)
        let sessions = read.days.flatMap(\.sessions)
        for session in sessions {
            let episodes = try journal.help(in: session)
            if !episodes.isEmpty { read.help[session.id] = episodes }
        }
        let endings = try journal.endings(of: sessions)
        for session in sessions {
            let titles = try journal.details(of: session).mapValues(\.title)
            let tallies = zip(session.orderedSteps.map(\.order), try journal.tallies(of: session))
            read.details[session.id] = SessionDetails(
                ending: endings[session.id] ?? .finished, titles: titles,
                tallies: Dictionary(tallies, uniquingKeysWith: { first, _ in first }))
        }
        read.block = try journal.blockPosition(for: person, at: now, blockWeeks: rules.blockWeeks)
        read.blockWeeks = try journal.blockWeeks(
            for: person, at: now, blockWeeks: rules.blockWeeks, goalDays: rules.weeklyDays,
            inARow: rules.cleanToPass)
        read.blockDaysToCome = read.blockWeeks.reduce(into: [:]) {
            $0[$1.number] = $1.daysToCome(at: now, calendar: calendar)
        }
        read.blockScales = try scalesWorkedOn(in: read.blockWeeks, by: person, from: journal)
        return read
    }

    /// Shows `read`, every part of it at once.
    private func show(_ read: MonthRead) {
        days = read.days
        quizzes = read.quizzes
        lessonDays = read.lessonDays
        isLessonToday = read.isLessonToday
        lessonFeelings = read.lessonFeelings
        comments = read.comments
        dayComments = read.dayComments
        periodComments = read.periodComments
        help = read.help
        details = read.details
        block = read.block
        blockWeeks = read.blockWeeks
        blockDaysToCome = read.blockDaysToCome
        blockScales = read.blockScales
    }

    /// The scale worked on in each of `weeks` that practiced scales, as
    /// the scale path reads `person`'s passes.
    private func scalesWorkedOn(
        in weeks: [BlockWeek], by person: Person, from journal: Journal
    ) throws -> [Int: GateProgress] {
        // A part passed before passes were dated counts from every week.
        let passes = try journal.gatePartPasses(for: person).map {
            GatePass(scaleID: $0.scaleID, part: $0.part, at: $0.at ?? .distantPast)
        }
        let slips = try journal.scaleColdRuns(for: person).values.joined().compactMap { run in
            run.relearnedPart.map { GatePass(scaleID: run.scaleID, part: $0, at: run.at) }
        }
        return weeks.filter(\.practicedScales).reduce(into: [:]) { scales, week in
            guard let end = calendar.date(byAdding: .day, value: 7, to: week.start) else { return }
            scales[week.number] = ScalePath.gateProgress(
                in: DateInterval(start: week.start, end: end), passes: passes, slips: slips)
        }
    }

    func showMonth(_ offset: Int, for person: Person?) {
        month = calendar.date(byAdding: .month, value: offset, to: month) ?? month
        refresh(for: person)
    }

    func isLessonDay(_ date: Date) -> Bool {
        lessonDays.contains(calendar.startOfDay(for: date))
    }

    /// Marks `date` as a lesson day, or unmarks it, as the journal has it:
    /// today can be changed with another month showing.
    func toggleLesson(_ date: Date, for person: Person?) {
        guard let journal, let person else { return }
        let day = calendar.startOfDay(for: date)
        problems.attempt(.notSaved("the lesson day", of: day)) { [self] in
            let isLesson = try journal.lesson(on: date, for: person, calendar: calendar) == nil
            try journal.setLessonDay(isLesson, on: date, for: person, calendar: calendar)
            refreshIfShowing(person)
        }
    }

    /// Saves how hard the lesson on `date` felt, keeping its note.
    func rateLesson(_ date: Date, _ feeling: PracticeSession.Feeling, for person: Person?) {
        guard let journal, let person else { return }
        let day = calendar.startOfDay(for: date)
        problems.attempt(.notSaved("how the lesson felt", of: day)) { [self] in
            let note = try journal.lesson(on: date, for: person, calendar: calendar)?.note ?? ""
            try journal.rateLesson(
                on: date, for: person, feeling: feeling, note: note, calendar: calendar)
            refreshIfShowing(person)
        }
    }

    /// How the lesson on `date` felt, if it was rated.
    func lessonFeeling(_ date: Date) -> PracticeSession.Feeling? {
        lessonFeelings[calendar.startOfDay(for: date)]
    }

    func expandAll() { expanded = Set(days.map(\.day)) }
    func collapseAll() { expanded = [] }
}

/// How a session ended and what its steps were, as the journal shows them.
/// A month of the person's practice and their block, read whole before
/// any of it shows; nothing read, as with no one practicing.
private struct MonthRead {
    var days: [JournalDay] = []
    var quizzes: [Date: QuizScoring.Day] = [:]
    var lessonDays: Set<Date> = []
    var isLessonToday = false
    var lessonFeelings: [Date: PracticeSession.Feeling] = [:]
    var comments: [UUID: [ReportComment]] = [:]
    var dayComments: [Date: [ReportComment]] = [:]
    var periodComments: [PeriodComment] = []
    var help: [UUID: [HelpEpisode]] = [:]
    var details: [UUID: SessionDetails] = [:]
    var block: BlockPosition?
    var blockWeeks: [BlockWeek] = []
    var blockDaysToCome: [Int: Int] = [:]
    var blockScales: [Int: GateProgress] = [:]
}

struct SessionDetails: Equatable {
    /// Finished, stopped early, or interrupted.
    let ending: PracticeSession.Ending
    /// What each step was, by its order, where it says more than its kind.
    let titles: [Int: String]
    /// What each step came to, by its order.
    let tallies: [Int: StepTally]
}

extension JournalModel {
    /// A model read for `library`'s person, showing the month that held
    /// ten days ago: the middle of the preview journal's three weeks.
    static func preview(_ library: PreviewLibrary) -> JournalModel {
        let tenDaysAgo = Calendar.current.date(byAdding: .day, value: -10, to: .now) ?? .now
        let model = JournalModel(
            journal: library.journal, problems: library.problems, now: tenDaysAgo)
        model.refresh(for: library.person)
        return model
    }
}
