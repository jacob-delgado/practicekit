import Foundation
import Journal
import Library
import Observation
import Practice
import Quiz
import SwiftData

/// The Progress screen's numbers for one person (docs/design.md,
/// *Progress*): whether practice is getting better, totals, charts and
/// plain findings. Everything is computed from the journal; nothing shows
/// a zero where there is simply no data.
@MainActor
@Observable
final class ProgressModel {
    enum Range: String, CaseIterable, Identifiable {
        case week = "Week"
        case month = "30 Days"
        case block = "12-Week Block"
        case all = "All"

        var id: Self { self }

        var days: Int? {
            switch self {
            case .week: 7
            case .month: 30
            case .block: 84
            case .all: nil
            }
        }
    }

    /// A measure of getting better: its verdict, the figures behind it,
    /// and what it is built from, or what starts it.
    struct Measure: Identifiable {
        let name: String
        let trend: Trend
        /// The figures behind the verdict ("72% → 75% clean"); nil before
        /// one.
        let figures: String?
        /// What it is built from, and from how many; how far it is from a
        /// verdict; or, with nothing to compare, what starts it.
        let evidence: String
        var id: String { name }

        /// How a measure says what it is built from.
        struct Wording {
            /// What it is built from: "Share of reps played clean".
            let about: String
            /// What it counts, a plural: "sessions".
            let things: String
            /// With nothing to compare, what starts it, a sentence.
            let toStart: String
        }

        /// `name`'s measure from `comparison`, with `figures` behind its
        /// verdict, said as `wording` says.
        init(name: String, comparison: Comparison, figures: String?, wording: Wording) {
            self.name = name
            trend = comparison.trend
            self.figures = figures
            evidence =
                switch comparison.reading {
                case .nothingYet: "\(wording.about). \(wording.toStart)"
                case .soFar(let recent, let before):
                    "\(wording.about): \(Comparison.said(recent: recent, before: before, counting: wording.things))."
                case .verdict:
                    "\(wording.about), from \(comparison.recent.count) recent and \(comparison.before.count) earlier \(wording.things)."
                }
        }
    }

    struct DayMinutes: Identifiable {
        let day: Date
        let practiced: Double
        let planned: Double
        var id: Date { day }
    }

    struct SessionClean: Identifiable {
        let date: Date
        let share: Double
        var id: Date { date }
    }

    struct BestSlot: Identifiable {
        let weekday: Int
        let part: BestTimes.PartOfDay
        let share: Double
        /// The reps played there.
        let reps: Int
        var id: String { "\(weekday)-\(part.rawValue)" }
    }

    var range = Range.month
    /// Whether the person has nothing at all to show yet, in any range:
    /// no practice day, minute of chord changes, card, quiz, song placed
    /// or scale begun.
    private(set) var hasNothingYet = false
    private(set) var measures: [Measure] = []
    /// The day the first comparison comes, practicing each day, while no
    /// measure has a verdict and it is still to come: one line, where five
    /// rows each said "Not enough yet". Nil once the measures show.
    private(set) var firstComparison: Date?
    private(set) var minutesPracticed = 0
    private(set) var sessionCount = 0
    private(set) var streak = (current: 0, longest: 0)
    private(set) var lessons = 0
    private(set) var songsByStatus: [(SongProgress.Status, Int)] = []
    private(set) var minutesByDay: [DayMinutes] = []
    private(set) var cleanBySession: [SessionClean] = []
    private(set) var paces: [StepPace: Int] = [:]
    private(set) var bestTimes: [BestSlot] = []

    /// How many sessions each week felt bad, OK and good.
    struct WeekFeeling: Identifiable {
        let week: Date
        let feeling: PracticeSession.Feeling
        let sessions: Int
        var id: String { "\(week.timeIntervalSince1970)-\(feeling.rawValue)" }
    }
    private(set) var feelingsByWeek: [WeekFeeling] = []
    private(set) var findings: [String] = []
    /// The tempo chart: its lines, and the one charted with all it shows,
    /// from one read.
    private(set) var tempo = TempoChart.empty
    /// Where the sections that share a name with another of their song's
    /// start, in seconds, by line, to tell them apart.
    private(set) var sectionStarts: [TempoLine: Double] = [:]
    /// The most-drilled changes' best minute each day, at most four
    /// changes, so each line stays tellable apart.
    private(set) var changeDays: [ChangeDay] = []
    /// Where the person's flash cards are now.
    private(set) var cards = CardTally(boxes: [], reviews: 0)
    /// The average day's share of flash cards right the first time they
    /// came up, in the range shown; nil with none answered.
    private(set) var cardsRightFirstTime: Double?
    /// Each topic's Daily Quiz rating at the end of each quiz day in range.
    private(set) var quizRatings: [RatingPoint] = []
    /// Each topic's Daily Quiz rating now.
    private(set) var quizStandings: [QuizTopic: QuizStanding] = [:]
    /// Days with a Daily Quiz ever, in the range or not.
    private(set) var quizDays = 0
    /// How many scales of the scale path are at each stage.
    private(set) var scaleStages: [Stage] = []
    /// The moment the numbers were read up to: the charts' days end with
    /// its day.
    private(set) var readAt = Date.now
    let journal: Journal?
    private let problems: LibraryProblems
    /// Whose progress shows: a read for someone else leaves it as it is.
    @ObservationIgnored private var shown = PersonShown()
    let calendar = Calendar.current

    init(journal: Journal?, problems: LibraryProblems) {
        self.journal = journal
        self.problems = problems
    }

    /// Reads everything again for `person`, up to now.
    func refresh(for person: Person?) {
        shown.person = person
        guard let journal, let person else { return }
        problems.attempt(.notRead("your progress")) { [self] in
            guard shown.shows(person) else { return }
            try load(for: person, from: journal, now: .now)
        }
    }

    /// Reads everything for `person` up to `now`, and shows it once all of
    /// it is read: a read that fails halfway leaves the last whole picture
    /// showing, never two ranges or two people mixed.
    private func load(for person: Person, from journal: Journal, now: Date) throws {
        show(try figures(for: person, from: journal, now: now))
    }

    /// Everything Progress shows for `person`, read up to `now`.
    private func figures(
        for person: Person, from journal: Journal, now: Date
    ) throws -> ProgressFigures {
        var figures = ProgressFigures(readAt: now)
        let all = DateInterval(start: .distantPast, end: now)
        // The range's whole days, as its charts draw them; All, every day.
        let start =
            range.days == nil
            ? .distantPast
            : DayAxis(lastDays: range.days, dataDays: [], today: now, calendar: calendar)
                .domain.lowerBound
        let span = DateInterval(start: start, end: now)
        let days = try journal.days(for: person, in: span)
        let sessions = days.flatMap(\.sessions)
        figures.feelingsByWeek = Self.feelings(of: sessions, calendar: calendar)
        figures.minutesPracticed = Int((days.map(\.practicedSeconds).reduce(0, +) / 60).rounded())
        figures.sessionCount = sessions.count
        figures.minutesByDay = Self.minutesByDay(days)
        figures.cleanBySession = Self.cleanBySession(sessions)
        let practiced = Array(try journal.practiceDays(for: person, in: all).keys)
        figures.streak = Streak.days(practiced: Set(practiced), today: now, calendar: calendar)
        let lessonDays = try journal.lessonDays(for: person, in: span)
        figures.lessons = lessonDays.count
        figures.songsByStatus = Self.byStatus(try journal.statuses(for: person))
        figures.tempo = try readTempo(for: person, from: journal, in: span)
        figures.scaleStages = Self.scaleStages(
            try journal.scaleProgress(for: person),
            histories: try journal.scaleHistories(for: person))
        figures.cards = Self.cardTally(Array(try journal.cardReviews(for: person).values))
        let firstTimes = try rightFirstTime(of: person, in: span)
        figures.cardsRightFirstTime =
            firstTimes.isEmpty ? nil : firstTimes.reduce(0, +) / Double(firstTimes.count)
        try readQuiz(into: &figures, for: person, from: journal, start: start)
        let changesEver = try journal.changeHistory(for: person, in: all)
        figures.changeDays = Self.changeDays(
            changesEver.filter { $0.at >= start }, calendar: calendar)
        let times = try journal.stepTimes(for: person)
        figures.paces = StepPace.counts(times.map { ($0.plannedSeconds, $0.actualSeconds) })
        figures.bestTimes = try bestTimes(in: sessions, from: journal)
        figures.measures = try measuresOfGettingBetter(for: person, now: now)
        figures.firstComparison = firstComparison(
            after: practiced, now: now, measures: figures.measures)
        figures.hasNothingYet =
            figures.streak.longest == 0 && changesEver.isEmpty && figures.cards.boxes.isEmpty
            && figures.quizDays == 0 && figures.songsByStatus.isEmpty && figures.scaleStages.isEmpty
        figures.findings =
            noticed(times: times, paces: figures.paces, bestTimes: figures.bestTimes)
            + (try noticed(sessions: sessions, lessonDays: Array(lessonDays), for: person, in: span))
        return figures
    }

    /// Shows `figures`, every one at once.
    private func show(_ figures: ProgressFigures) {
        readAt = figures.readAt
        hasNothingYet = figures.hasNothingYet
        measures = figures.measures
        firstComparison = figures.firstComparison
        minutesPracticed = figures.minutesPracticed
        sessionCount = figures.sessionCount
        streak = figures.streak
        lessons = figures.lessons
        songsByStatus = figures.songsByStatus
        minutesByDay = figures.minutesByDay
        cleanBySession = figures.cleanBySession
        paces = figures.paces
        bestTimes = figures.bestTimes
        feelingsByWeek = figures.feelingsByWeek
        findings = figures.findings
        tempo = figures.tempo
        changeDays = figures.changeDays
        cards = figures.cards
        cardsRightFirstTime = figures.cardsRightFirstTime
        quizRatings = figures.quizRatings
        quizStandings = figures.quizStandings
        quizDays = figures.quizDays
        scaleStages = figures.scaleStages
    }

    /// Each day's minutes practiced and planned.
    private static func minutesByDay(_ days: [JournalDay]) -> [DayMinutes] {
        days.map { day in
            DayMinutes(
                day: day.day, practiced: day.practicedSeconds / 60,
                planned: Double(day.sessions.map(\.plannedMinutes).reduce(0, +)))
        }
    }

    /// Each session's share of reps played clean, cold runs aside; none
    /// for a session without a rep.
    private static func cleanBySession(_ sessions: [PracticeSession]) -> [SessionClean] {
        sessions.compactMap { session in
            let reps = Self.reps(in: session).filter { !$0.isColdRun }
            guard !reps.isEmpty else { return nil }
            return SessionClean(
                date: session.startedAt,
                share: Double(reps.filter(\.isClean).count) / Double(reps.count))
        }
    }

    /// The Daily Quiz's ratings each day from `start`, its standings now,
    /// and its days ever, into `figures`.
    private func readQuiz(
        into figures: inout ProgressFigures, for person: Person, from journal: Journal,
        start: Date
    ) throws {
        let quiz = try QuizRecords.all(in: journal, for: person)
        figures.quizRatings = QuizRecords.ratingPoints(quiz, from: start)
        figures.quizStandings = QuizRating.standings(from: quiz)
        figures.quizDays = Set(quiz.map(\.day)).count
    }

    /// Each slot of the week's grid with reps in `sessions`, each rep read
    /// against its item.
    private func bestTimes(
        in sessions: [PracticeSession], from journal: Journal
    ) throws -> [BestSlot] {
        let reps = try sessions.flatMap { try journal.itemReps(of: $0) }.flatMap { item, reps in
            reps.filter { !$0.isColdRun }.map {
                BestTimes.Rep(at: $0.playedAt, isClean: $0.isClean, item: item)
            }
        }
        return BestTimes.grid(reps, calendar: calendar).flatMap { weekday, slots in
            slots.map {
                BestSlot(weekday: weekday, part: $0.key, share: $0.value.clean, reps: $0.value.reps)
            }
        }
    }

    static func reps(in session: PracticeSession) -> [RepRecord] {
        session.orderedSteps.flatMap(\.orderedReps)
    }

    /// The tempo chart read for `person` over `interval`, charting the
    /// line charted now if it still has a day in the range.
    private func readTempo(
        for person: Person, from journal: Journal, in interval: DateInterval
    ) throws -> TempoChart {
        // Read once, ever, whatever the range: how far past full speed a
        // song is takes every day, and the range is a part of it.
        let ever = DateInterval(start: .distantPast, end: interval.end)
        let firstDay = calendar.startOfDay(for: interval.start)
        let read = TempoChart.Read(
            held: try journal.heldTempoLines(
                for: person, in: ever, inARow: AppSettings.rules.cleanToPass, calendar: calendar),
            coldRuns: try journal.coldRuns(for: person, in: ever, calendar: calendar),
            coldRunsOverALoop: try journal.coldRunsOverALoop(
                for: person, in: DateInterval(start: firstDay, end: interval.end),
                calendar: calendar),
            canPlay: try journal.canPlayDates(for: person), firstDay: firstDay)
        return TempoChart(read, charting: tempo.line, calendar: calendar)
    }

    /// Charts `line` from what was read, or the most recent line if it
    /// has no day in the range.
    func chart(_ line: TempoLine) {
        tempo = tempo.charting(line, calendar: calendar)
    }

}

/// Reading the journal's records into what the screen shows.
extension ProgressModel {
    /// How many songs have each status, statuses with none left out.
    private static func byStatus(
        _ statuses: [String: SongProgress.Status]
    ) -> [(SongProgress.Status, Int)] {
        SongProgress.Status.allCases.compactMap { status in
            let count = statuses.values.filter { $0 == status }.count
            return count > 0 ? (status, count) : nil
        }
    }

    /// Rated sessions counted by week and feeling, weeks oldest first.
    static func feelings(of sessions: [PracticeSession], calendar: Calendar) -> [WeekFeeling] {
        let rated = sessions.compactMap { session -> (Date, PracticeSession.Feeling)? in
            guard let feeling = session.feeling,
                let week = calendar.dateInterval(of: .weekOfYear, for: session.startedAt)?.start
            else { return nil }
            return (week, feeling)
        }
        let counts = Dictionary(grouping: rated) {
            "\($0.0.timeIntervalSince1970)-\($0.1.rawValue)"
        }
        return counts.values.compactMap { group in
            group.first.map { WeekFeeling(week: $0.0, feeling: $0.1, sessions: group.count) }
        }
        .sorted { ($0.week, $0.feeling.rawValue) < ($1.week, $1.feeling.rawValue) }
    }

    static func name(_ part: BestTimes.PartOfDay) -> String {
        switch part {
        case .morning: "mornings"
        case .afternoon: "afternoons"
        case .evening: "evenings"
        case .lateNight: "late nights"
        }
    }
}

extension ProgressModel {
    /// Reads where the sections with a line start, from `songs`' section
    /// files, for those that share a name with another of their song's:
    /// a found song's choruses are all "Chorus".
    func readSectionStarts(of songs: [Song]) {
        let sections = tempo.lines.filter { $0.sectionID != nil }
        let byName = Dictionary(grouping: sections) { [$0.songPath, tempo.sectionNames[$0] ?? ""] }
        let repeated = byName.values.filter { $0.count > 1 }.flatMap(\.self)
        var read: [String: SongSections] = [:]
        sectionStarts = repeated.reduce(into: [:]) { starts, line in
            guard let song = songs.first(where: { $0.relativePath == line.songPath }) else {
                return
            }
            let kept = read[line.songPath] ?? SongSections.peek(from: song.folder)
            read[line.songPath] = kept
            starts[line] = kept.all.first { $0.id.uuidString == line.sectionID }?.start
        }
    }
}

extension ProgressModel {
    /// A chart's days: the range shown, ending today, or over All, every
    /// day from the first of `days`.
    func dayAxis(for days: [Date]) -> DayAxis {
        DayAxis(lastDays: range.days, dataDays: days, today: readAt, calendar: calendar)
    }
}

extension ProgressModel {
    /// A model read for `library`'s person, for previews.
    static func preview(_ library: PreviewLibrary) -> ProgressModel {
        let model = ProgressModel(journal: library.journal, problems: library.problems)
        model.refresh(for: library.person)
        return model
    }
}

/// Everything Progress shows for one person, read whole before any of it
/// shows; nothing read, as before a first read.
private struct ProgressFigures {
    let readAt: Date
    var hasNothingYet = false
    var measures: [ProgressModel.Measure] = []
    var firstComparison: Date?
    var minutesPracticed = 0
    var sessionCount = 0
    var streak = (current: 0, longest: 0)
    var lessons = 0
    var songsByStatus: [(SongProgress.Status, Int)] = []
    var minutesByDay: [ProgressModel.DayMinutes] = []
    var cleanBySession: [ProgressModel.SessionClean] = []
    var paces: [StepPace: Int] = [:]
    var bestTimes: [ProgressModel.BestSlot] = []
    var feelingsByWeek: [ProgressModel.WeekFeeling] = []
    var findings: [String] = []
    var tempo = TempoChart.empty
    var changeDays: [ProgressModel.ChangeDay] = []
    var cards = ProgressModel.CardTally(boxes: [], reviews: 0)
    var cardsRightFirstTime: Double?
    var quizRatings: [RatingPoint] = []
    var quizStandings: [QuizTopic: QuizStanding] = [:]
    var quizDays = 0
    var scaleStages: [ProgressModel.Stage] = []
}
