import Accessibility
import Foundation
import Journal
import Library
import Observation
import Practice
import Quiz

/// The journal screen: a month of practice and the days in it.
@MainActor
@Observable
@dynamicMemberLookup
final class JournalModel {
    /// What the page shows: nothing but its title before the month's
    /// first read, never a month not read, which would say no practice to
    /// someone with a history; then the month read whole.
    enum Shown {
        case notRead
        /// The month shown and everything in it, read whole for one
        /// person.
        case read(MonthRead)
    }

    private(set) var shown = Shown.notRead
    var expanded: Set<Date> = []
    /// The day last opened from the calendar, for the page to bring into
    /// view once its row is laid out: a scroll in the same turn as the
    /// row's insertion finds nothing to scroll to.
    private(set) var revealed: Revealed?
    /// The days without practice opened from the calendar, to mark as
    /// lesson days, and those unmarked with their row open: each listed
    /// in its month until it closes, or the page is left. One marked
    /// stays listed as a lesson day.
    private var openedWithoutPractice: Set<Date> = []
    let rules = PracticeRules()
    private let journal: Journal
    private let problems: PersonProblems
    /// Edit › Undo Unmark Lesson Day, while the page shows.
    let undo = UndoOffers()
    private let calendar = Calendar.current
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?
    /// The read of a month under way, if one is: a newer one cancels it.
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// What ends the main actor's turn between the read's parts.
    @ObservationIgnored private let between: @MainActor () async -> Void
    /// Nothing read, before a first read: the month a first read reads.
    @ObservationIgnored private let unread: MonthRead
    /// The first of the month last asked for: the one shown, or one being
    /// read. A move steps from it and a refresh reads it, so a click
    /// during a read counts and a refresh can't undo it.
    @ObservationIgnored private var asked: Date

    /// `person`'s journal, showing the month of `now` once read, each part
    /// of a month's read in a turn of its own, ended by `between`.
    init(
        for person: Person?, journal: Journal, problems: PersonProblems, now: Date = .now,
        between: @escaping @MainActor () async -> Void = { await Task.yield() }
    ) {
        self.person = person
        self.journal = journal
        self.problems = problems
        self.between = between
        unread = MonthRead(
            person: person?.id,
            month: Calendar.current.dateInterval(of: .month, for: now)?.start ?? now)
        asked = unread.month
    }

    /// Whether the month shown has been read: before, the page shows its
    /// title alone.
    var isRead: Bool {
        if case .read = shown { true } else { false }
    }

    /// The month shown, or nothing read before a first read.
    private var monthRead: MonthRead {
        guard case .read(let read) = shown else { return unread }
        return read
    }

    /// A part of the month shown, by name: `days` is `monthRead.days`.
    subscript<Value>(dynamicMember keyPath: KeyPath<MonthRead, Value>) -> Value {
        monthRead[keyPath: keyPath]
    }

    /// The first day of the month shown.
    var month: Date { monthRead.month }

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

    /// Every day of the month shown with practice, a quiz or a lesson,
    /// and each opened from the calendar, newest first: a practice day as
    /// the journal counts it, at its start here.
    var entryDates: [Date] {
        let others = monthRead.lessonDays.union(openedWithoutPractice).filter {
            calendar.isDate($0, equalTo: month, toGranularity: .month)
        }
        return Set(monthRead.days.map(\.day) + monthRead.quizzes.keys + others).sorted(by: >)
    }

    /// Whether the month shown has nothing of its own: no practice, no
    /// quiz and no lesson day. A day opened from the calendar is not one
    /// until it is marked, so the month's words saying what fills it
    /// stay above it.
    var monthIsEmpty: Bool {
        let lessons = monthRead.lessonDays.filter {
            calendar.isDate($0, equalTo: month, toGranularity: .month)
        }
        return monthRead.days.isEmpty && monthRead.quizzes.isEmpty && lessons.isEmpty
    }

    /// Whether the page offers Start Today's Session: in a month with no
    /// practice and no quiz, lesson days or not, as who marked a lesson
    /// is about to practice.
    var offersStart: Bool { monthRead.days.isEmpty && monthRead.quizzes.isEmpty }

    /// Opens `date`'s day in the list below the calendar: a day without
    /// practice too, listed while the page shows, so it can be marked a
    /// lesson day as a day with practice can.
    func open(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        if self.day(day) == nil { openedWithoutPractice.insert(day) }
        expanded.insert(day)
        revealed = Revealed(day: day)
    }

    /// A day opened from the calendar, to bring into view: each opening
    /// another, so the same day opened again is shown again.
    struct Revealed: Equatable {
        let day: Date
        private let opening = UUID()

        init(day: Date) {
            self.day = day
        }
    }

    /// Closes `date`'s day in the list: one without practice, a quiz or
    /// a lesson leaves it, so days opened only to look don't pile up.
    func close(_ date: Date) {
        let day = calendar.startOfDay(for: date)
        expanded.remove(day)
        openedWithoutPractice.remove(day)
    }

    /// Closes the days without practice opened from the calendar, as the
    /// page is left: shown again, a day opened only to look is gone from
    /// the list, and none is brought into view again.
    func forgetOpened() {
        expanded.subtract(openedWithoutPractice)
        openedWithoutPractice = []
        revealed = nil
    }

    /// The day the person's history began, as far as the month shown
    /// says: the day they were added, or an earlier day of the month
    /// practiced. Nil while nobody practices.
    var historyBegan: Date? {
        guard let person else { return nil }
        return ([calendar.startOfDay(for: person.createdAt)] + monthRead.days.map(\.day)).min()
    }

    /// The quiz taken on `date`'s day, if any.
    func quiz(_ date: Date) -> QuizScoring.Day? {
        monthRead.quizzes[calendar.startOfDay(for: date)]
    }

    func day(_ date: Date) -> JournalDay? {
        monthRead.days.first { calendar.isDate($0.day, inSameDayAs: date) }
    }

    /// Reads the month last asked for again.
    func refresh() {
        load(asked)
    }

    /// Reads `month`, the first of a month, and shows it once all of it is
    /// read, in place of a read under way. A read that fails keeps the
    /// month shown. The read's first part runs at once, in the caller's
    /// turn.
    private func load(_ month: Date) {
        asked = month
        loading?.cancel()
        guard let person, let interval = calendar.dateInterval(of: .month, for: month)
        else {
            show(MonthRead(person: person?.id, month: month))
            return
        }
        loading = Task.immediate { [weak self] in
            await self?.read(month, for: person, in: interval)
        }
    }

    /// Shows the month `offset` months from the one last asked for, which
    /// a read under way may not show yet; if it can't be read, the month
    /// shown stays, and Try Again reads it.
    func showMonth(_ offset: Int) {
        load(calendar.date(byAdding: .month, value: offset, to: asked) ?? asked)
    }

    /// Shows the month `date` falls in, unless it is the one last asked
    /// for.
    func showMonth(of date: Date) {
        guard let month = calendar.dateInterval(of: .month, for: date)?.start, month != asked
        else { return }
        load(month)
    }

    func isLessonDay(_ date: Date) -> Bool {
        monthRead.lessonDays.contains(calendar.startOfDay(for: date))
    }

    /// The lesson on `date`'s day as its row shows it: none, or how it
    /// felt and its note.
    func lesson(on date: Date) -> LessonMark {
        let day = calendar.startOfDay(for: date)
        guard monthRead.lessonDays.contains(day) else { return .notMarked }
        return .marked(monthRead.lessonFeelings[day], note: monthRead.lessonNotes[day] ?? "")
    }

    /// Marks `date` as a lesson day, or unmarks it, as the journal has it:
    /// today can be changed with another month showing. Once saved it
    /// shows at once; the month read again confirms it. Unmarking takes
    /// the lesson's rating and note with it, so Edit › Undo Unmark Lesson
    /// Day brings them back.
    func toggleLesson(_ date: Date) {
        guard let person else { return }
        let day = calendar.startOfDay(for: date)
        problems.attempt(.notSaved("the lesson day", of: day)) { [self] in
            let unmarked = try journal.lesson(on: date, for: person, calendar: calendar)
            let isLesson = unmarked == nil
            try journal.setLessonDay(isLesson, on: date, for: person, calendar: calendar)
            if let unmarked {
                let (feeling, note) = (unmarked.feeling, unmarked.note)
                undo.offer(Self.unmarkName) { [weak self] in
                    self?.putBackLesson(on: day, feeling: feeling, note: note)
                }
            }
            let isToday = calendar.isDateInToday(day)
            showSaved {
                if isLesson {
                    $0.markLesson(on: day, isToday: isToday)
                } else {
                    $0.unmarkLesson(on: day, isToday: isToday)
                }
            }
            // Unmarked with its row open, a day without practice keeps
            // the row, Mark as Lesson Day under the pointer where Unmark
            // was, to put a click made by mistake right.
            if !isLesson, self.day(day) == nil, expanded.contains(day) {
                openedWithoutPractice.insert(day)
            }
            refresh()
        }
    }

    /// Saves how hard the lesson on `date` felt, keeping its note, which
    /// makes it a lesson day. Once saved it shows at once; the month read
    /// again confirms it.
    func rateLesson(_ date: Date, _ feeling: PracticeSession.Feeling) {
        guard let person else { return }
        let day = calendar.startOfDay(for: date)
        problems.attempt(.notSaved("how the lesson felt", of: day)) { [self] in
            let note = try journal.lesson(on: date, for: person, calendar: calendar)?.note ?? ""
            try journal.rateLesson(
                on: date, for: person, feeling: feeling, note: note, calendar: calendar)
            showSaved { $0.rateLesson(on: day, feeling, isToday: calendar.isDateInToday(day)) }
            refresh()
        }
    }

    /// Keeps `note` as the note of the lesson on `date`, as it's typed:
    /// each change saved at once, as Session Saved's note is, so quitting,
    /// closing the window or choosing someone else loses none of it. It
    /// marks no day, and shows at once with no month read after each key.
    func keepLessonNote(_ date: Date, _ note: String) {
        guard let person else { return }
        let day = calendar.startOfDay(for: date)
        problems.attempt(.notSaved("the lesson's notes", of: day)) { [self] in
            try journal.setLessonNote(note, on: date, for: person, calendar: calendar)
            showSaved { $0.lessonNotes[day] = note }
        }
    }

    /// What Edit › Undo and Redo call unmarking a lesson day.
    static let unmarkName = "Unmark Lesson Day"

    /// Puts back the lesson on `day` as it was unmarked, how it felt and
    /// its note, as Edit › Undo Unmark Lesson Day; Redo unmarks it again.
    private func putBackLesson(on day: Date, feeling: PracticeSession.Feeling?, note: String) {
        guard let person else { return }
        problems.attempt(.notSaved("the lesson day", of: day)) { [self] in
            try journal.rateLesson(
                on: day, for: person, feeling: feeling, note: note, calendar: calendar)
            undo.offer(Self.unmarkName) { [weak self] in self?.toggleLesson(day) }
            showSaved {
                $0.putBackLesson(
                    on: day, feeling: feeling, note: note, isToday: calendar.isDateInToday(day))
            }
            refresh()
        }
    }

    /// Shows a change just saved in the month shown, with no wait for the
    /// month's read: a click answered at once. Before a first read there
    /// is no month shown to change.
    private func showSaved(_ change: (inout MonthRead) -> Void) {
        guard case .read(var read) = shown else { return }
        change(&read)
        shown = .read(read)
    }

    func expandAll() { expanded = Set(entryDates) }
    func collapseAll() {
        expanded = []
        openedWithoutPractice = []
    }
}

/// The month's read, in three parts, with the main actor's turn ended
/// between: its facts; its sessions' step tallies, a few sessions a
/// part; and the block's weeks, a few weeks a part, as a long read. Each
/// part reads afresh, by ids, and copies values, so a session gone
/// between parts is left out, never read.
extension JournalModel {
    /// Reads `month`, the first of the month `interval`, for `person`;
    /// Try Again reads it anew. A month that can't be read is asked for no
    /// more: the month shown stays, and a move steps from it.
    private func read(_ month: Date, for person: Person, in interval: DateInterval) async {
        let problem = LibraryProblems.Problem.notRead("this month's practice")
        let readAgain: @MainActor () -> Void = { [weak self] in self?.load(month) }
        let isRead = await problems.attempt(problem, beginAgain: readAgain) { [self] in
            do {
                show(try await read(month, for: person, in: interval, now: .now))
            } catch is CancellationError {
                // A newer read, or a removal, took over: the month shown
                // stays.
            }
        }
        if !isRead, !Task.isCancelled { asked = self.month }
    }

    /// Shows `read`, and says its month to VoiceOver when it is another
    /// month than the one shown: the title changes silently.
    private func show(_ read: MonthRead) {
        let moved = read.month != month
        shown = .read(read)
        guard moved else { return }
        AccessibilityNotification.Announcement(
            read.month.formatted(.dateTime.month(.wide).year())
        ).post()
    }

    /// `person`'s practice in `month`, the first of the month `interval`,
    /// and their block as of `now`.
    private func read(
        _ month: Date, for person: Person, in interval: DateInterval, now: Date
    ) async throws -> MonthRead {
        var read = try facts(of: month, for: person, in: interval, now: now)
        let scales = try scaleMarks(of: person)
        let sessions = read.days.flatMap(\.sessions)
        let endings = Dictionary(
            sessions.map { ($0.id, $0.ending ?? .finished) },
            uniquingKeysWith: { first, _ in first })
        let ids = sessions.map(\.id)
        for part in stride(from: 0, to: ids.count, by: Journal.sessionsTalliedAPart) {
            await between()
            try Task.checkCancellation()
            let some = Array(ids[part..<min(part + Journal.sessionsTalliedAPart, ids.count)])
            for (id, tallies) in try journal.tallies(
                ofSessions: some, of: person, in: interval, calendar: calendar)
            {
                read.details[id] = SessionDetails(
                    ending: endings[id] ?? .finished, tallies: tallies)
            }
        }
        await between()
        read.blockWeeks = try await journal.blockWeeks(
            for: person, at: now, blockWeeks: rules.blockWeeks, goalDays: rules.weeklyDays,
            inARow: rules.cleanToPass, calendar: calendar, between: between)
        read.blockDaysToCome = read.blockWeeks.reduce(into: [:]) {
            $0[$1.number] = $1.daysToCome(at: now, calendar: calendar)
        }
        read.blockScales = scalesWorkedOn(in: read.blockWeeks, as: scales)
        return read
    }

    /// The month's facts, its read's first part: its days, quiz days,
    /// lessons, comments and help, and where `now` falls in the blocks.
    private func facts(
        of month: Date, for person: Person, in interval: DateInterval, now: Date
    ) throws -> MonthRead {
        var read = MonthRead(person: person.id, month: month)
        read.days = try journal.days(for: person, in: interval, calendar: calendar)
        read.quizzes = try Dictionary(
            QuizScoring.days(
                from: QuizRecords.answers(in: journal, for: person, during: interval)
            )
            .map { (calendar.startOfDay(for: $0.day), $0) },
            uniquingKeysWith: { first, _ in first })
        let lessons = try journal.lessons(for: person, in: interval, calendar: calendar)
        read.lessonDays = Set(lessons.map { $0.day.start(in: calendar) })
        read.isLessonToday = try journal.lesson(on: now, for: person, calendar: calendar) != nil
        for lesson in lessons {
            let day = lesson.day.start(in: calendar)
            read.lessonFeelings[day] = lesson.feeling
            read.lessonNotes[day] = lesson.note
        }
        for comment in try journal.comments(for: person) {
            switch comment.subject {
            case .session(let id): read.comments[id, default: []].append(comment)
            case .day(let day):
                read.dayComments[day.start(in: calendar), default: []].append(comment)
            case .period: break
            }
        }
        read.periodComments = try journal.periodComments(for: person, in: interval)
        for session in read.days.flatMap(\.sessions) {
            let episodes = try journal.help(in: session)
            if !episodes.isEmpty { read.help[session.id] = episodes }
        }
        read.block = try journal.blockPosition(
            for: person, at: now, blockWeeks: rules.blockWeeks, calendar: calendar)
        return read
    }

    /// `person`'s gate parts passed and put back, as the scale path reads
    /// them.
    private func scaleMarks(of person: Person) throws -> (passes: [GatePass], slips: [GatePass]) {
        let passes = try journal.gatePartPasses(for: person).map {
            GatePass(scaleID: $0.scaleID, part: $0.part, at: $0.at)
        }
        let slips = try journal.scaleSlips(for: person).compactMap { run in
            run.relearnedPart.map { GatePass(scaleID: run.scaleID, part: $0, at: run.at) }
        }
        return (passes, slips)
    }

    /// The scale worked on in each of `weeks` that practiced scales, as
    /// the scale path reads `scales`, the person's passes and slips.
    private func scalesWorkedOn(
        in weeks: [BlockWeek], as scales: (passes: [GatePass], slips: [GatePass])
    ) -> [Int: GateProgress] {
        weeks.filter(\.practicedScales).reduce(into: [:]) { worked, week in
            guard let end = calendar.date(byAdding: .day, value: 7, to: week.start) else { return }
            worked[week.number] = ScalePath.gateProgress(
                in: DateInterval(start: week.start, end: end), passes: scales.passes,
                slips: scales.slips)
        }
    }
}

/// A month of one person's practice and their block, read whole before
/// any of it shows; nothing read, as with no one practicing.
struct MonthRead {
    /// Whose practice it is; nil with no one to show.
    let person: UUID?
    /// The first day of the month.
    let month: Date
    var days: [JournalDay] = []
    /// The month's Daily Quiz days, by day.
    var quizzes: [Date: QuizScoring.Day] = [:]
    /// The month's lesson days.
    var lessonDays: Set<Date> = []
    /// Whether today is a lesson day, whichever month is showing.
    var isLessonToday = false
    /// How each rated lesson went, by its day.
    var lessonFeelings: [Date: PracticeSession.Feeling] = [:]
    /// Each lesson's note, by its day.
    var lessonNotes: [Date: String] = [:]
    /// Reviewers' comments, by the session they are about.
    var comments: [UUID: [ReportComment]] = [:]
    /// Reviewers' comments on whole days, by the start of the day.
    var dayComments: [Date: [ReportComment]] = [:]
    /// Reviewers' comments on a report's days as a whole, those days
    /// touching the month, in the order received.
    var periodComments: [PeriodComment] = []
    /// Each time the coach offered help, by session.
    var help: [UUID: [HelpEpisode]] = [:]
    /// How each session ended and what its steps were, by session.
    var details: [UUID: SessionDetails] = [:]
    var block: BlockPosition?
    /// Every week of the current block.
    var blockWeeks: [BlockWeek] = []
    /// The days still to come in each week of the block, by week number.
    var blockDaysToCome: [Int: Int] = [:]
    /// The scale worked on in each week that practiced scales, by week
    /// number, with its gate's parts passed by the week's end.
    var blockScales: [Int: GateProgress] = [:]
}

extension MonthRead {
    /// `day`, the start of a day, marked a lesson day, as saved. `isToday`
    /// says whether it is today.
    mutating func markLesson(on day: Date, isToday: Bool) {
        lessonDays.insert(day)
        if isToday { isLessonToday = true }
    }

    /// `day`, the start of a day, no longer a lesson day, as saved: its
    /// rating and note go with it. `isToday` says whether it is today.
    mutating func unmarkLesson(on day: Date, isToday: Bool) {
        lessonDays.remove(day)
        lessonFeelings[day] = nil
        lessonNotes[day] = nil
        if isToday { isLessonToday = false }
    }

    /// The lesson on `day`, the start of a day, put back as it was
    /// unmarked: how it felt, if rated, and its note. `isToday` says
    /// whether it is today.
    mutating func putBackLesson(
        on day: Date, feeling: PracticeSession.Feeling?, note: String, isToday: Bool
    ) {
        markLesson(on: day, isToday: isToday)
        lessonFeelings[day] = feeling
        lessonNotes[day] = note
    }

    /// The lesson on `day`, the start of a day, rated `feeling`, as saved,
    /// which makes it a lesson day. `isToday` says whether it is today.
    mutating func rateLesson(on day: Date, _ feeling: PracticeSession.Feeling, isToday: Bool) {
        markLesson(on: day, isToday: isToday)
        lessonFeelings[day] = feeling
    }
}

/// How a session ended and what its steps were, as the journal shows them.
struct SessionDetails: Equatable {
    /// Finished, stopped early, or interrupted.
    let ending: PracticeSession.Ending
    /// What each step came to, by its order.
    let tallies: [Int: StepTally]
}

extension JournalModel {
    /// A model for `library`'s person, showing the month that held ten
    /// days ago, the middle of the preview journal's three weeks, read
    /// before the first frame, which a static render draws: its reads end
    /// no turn. `setUp` then acts on it as a person would.
    static func preview(
        _ library: PreviewLibrary, setUp: (JournalModel) -> Void = { _ in }
    ) -> JournalModel {
        let model = preview(library, between: {})
        model.refresh()
        setUp(model)
        return model
    }

    /// A model for `library`'s person, as the page first shows it: its
    /// read ends a turn between parts, as the app's does, so a static
    /// render draws the page before the month is read.
    static func unread(_ library: PreviewLibrary) -> JournalModel {
        preview(library, between: { await Task.yield() })
    }

    /// A model for `library`'s person, showing the month that held ten
    /// days ago once read, its read's turns ended by `between`.
    private static func preview(
        _ library: PreviewLibrary, between: @escaping @MainActor () async -> Void
    ) -> JournalModel {
        let tenDaysAgo = Calendar.current.date(byAdding: .day, value: -10, to: .now) ?? .now
        return JournalModel(
            for: library.person, journal: library.journal,
            problems: library.problems.owned(by: nil), now: tenDaysAgo, between: between)
    }
}
