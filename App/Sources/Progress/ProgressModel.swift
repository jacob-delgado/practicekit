import Analysis
import Coaching
import Foundation
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary
import Quiz

/// The Progress screen's numbers for one person (docs/design.md,
/// *Progress*): whether practice is getting better, totals, charts and
/// plain findings. Everything is computed from the journal; nothing shows
/// a zero where there is simply no data.
@MainActor
@Observable
@dynamicMemberLookup
final class ProgressModel {
    /// The days the totals and charts cover, counted back from today,
    /// whole days with today among them, never a calendar week, which
    /// starts on the Mac's first day of the week, nor the Journal's block
    /// of 12 weeks, which starts on the first session. One week is said
    /// as 7 days; 12 weeks is a length, 84 days, and is named so.
    enum Range: String, CaseIterable, Identifiable {
        case lastSevenDays = "Last 7 Days"
        case lastThirtyDays = "Last 30 Days"
        case lastTwelveWeeks = "Last 12 Weeks"
        case all = "All"

        var id: Self { self }

        var days: Int? {
            switch self {
            case .lastSevenDays: 7
            case .lastThirtyDays: 30
            case .lastTwelveWeeks: 84
            case .all: nil
            }
        }

        /// The range's days in words, after "in": "the last 7 days"; nil
        /// for All, which has none to name.
        var said: String? {
            switch self {
            case .lastSevenDays: "the last 7 days"
            case .lastThirtyDays: "the last 30 days"
            case .lastTwelveWeeks: "the last 12 weeks"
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
        /// Why About the same sits beside figures that differ: "Within
        /// your usual ups and downs", which 60% against 78% read as a
        /// slip glossed over without; nil otherwise.
        let whyAboutTheSame: String?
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
        /// verdict, said as `wording` says, the spans named as the heading
        /// names them, and About the same beside figures that differ
        /// saying why.
        init(name: String, comparison: Comparison, figures: String?, wording: Wording) {
            self.name = name
            trend = comparison.trend
            self.figures = figures
            whyAboutTheSame =
                comparison.isWithinUsualThoughDifferent ? "Within your usual ups and downs" : nil
            evidence =
                switch comparison.reading {
                case .nothingYet: "\(wording.about). \(wording.toStart)"
                case .soFar(let recent, let before):
                    "\(wording.about): \(Comparison.said(recent: recent, before: before, counting: wording.things))."
                case .verdict:
                    "\(wording.about), from \(Comparison.from(recent: comparison.recent.count, before: comparison.before.count, counting: wording.things))."
                }
        }
    }

    struct DayMinutes: Identifiable {
        let day: Date
        let practiced: Double
        let planned: Double
        var id: Date { day }
    }

    struct BestSlot: Identifiable {
        let weekday: Int
        let part: BestTimes.PartOfDay
        /// Its reps, how many clean, and how much cleaner than usual.
        let slot: BestTimes.Slot
        /// Whether it is the time the person plays cleanest
        /// (`BestTimes.cleanest(in:)`).
        var isCleanest = false
        var id: String { "\(weekday)-\(part.rawValue)" }
    }

    /// How many sessions each week felt bad, OK and good.
    struct WeekFeeling: Identifiable {
        let week: Date
        let feeling: PracticeSession.Feeling
        let sessions: Int
        var id: String { "\(week.timeIntervalSince1970)-\(feeling.rawValue)" }
    }
    /// What the page shows: nothing of the figures until the first read
    /// ends, so a person with a history never sees zeros meanwhile; then
    /// the figures read, kept through each later read until it ends.
    enum Shown {
        case notRead
        /// Everything shown, read whole for one person over one range.
        case read(ProgressFigures)
    }
    private(set) var shown = Shown.notRead
    /// The read of the figures under way, if one is.
    private(set) var rangeRead: RangeRead?
    /// How far the read under way has come, once it shows: the reading bar
    /// alone reads it, so the page isn't drawn again at each slice.
    private(set) var sessionsRead: SessionsRead?
    @ObservationIgnored private var sessionsReadSoFar: SessionsRead?
    @ObservationIgnored private var reader: Task<Void, Never>?
    /// How long a read goes before its progress shows: a short one never
    /// flashes a bar.
    static let readingShowsAfter = Duration.milliseconds(500)

    /// A read of the figures over a range, under way.
    struct RangeRead: Equatable {
        let id = UUID()
        /// The range it reads, shown picked at once.
        let range: Range
        /// Whether it has run long enough to show how far it has come.
        var isShown = false
    }
    /// Where the sections that share a name with another of their song's
    /// start, in seconds, by line, to tell them apart.
    private(set) var sectionStarts: [TempoLine: Double] = [:]
    /// The way back out from each charted section to the whole song, by
    /// line, through each section it lies in: "all of Chorus" for a hard
    /// bar marked in the chorus.
    private(set) var waysOut: [TempoLine: String] = [:]
    let journal: Journal
    private let problems: PersonProblems
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?
    let calendar = Calendar.current

    init(for person: Person?, journal: Journal, problems: PersonProblems) {
        self.person = person
        self.journal = journal
        self.problems = problems
        unread = ProgressFigures(person: person?.id, range: .lastThirtyDays, readAt: .now)
    }

    /// Nothing read, before a first read: a figure's default, which the
    /// page never shows, and the range a first read covers.
    @ObservationIgnored fileprivate let unread: ProgressFigures

    /// Reads everything again, over the range shown, up to now.
    func refresh() {
        load(over: range)
    }

    /// Shows `range`; if it can't be read, the range shown stays, with its
    /// figures, and Try Again reads `range`.
    func choose(_ range: Range) {
        load(over: range)
    }

    /// Stops the read under way, as the screen goes: the figures shown
    /// stay.
    func stopReading() {
        reader?.cancel()
    }

    /// Reads everything over `range`, up to now, and shows it once all of
    /// it is read, in place of a read under way. A read that fails keeps
    /// the figures shown.
    private func load(over range: Range) {
        guard let person else { return }
        reader?.cancel()
        let read = RangeRead(range: range)
        rangeRead = read
        sessionsRead = nil
        sessionsReadSoFar = nil
        reader = Task { [weak self] in
            await self?.read(over: range, for: person, as: read.id)
            guard let self, rangeRead?.id == read.id else { return }
            rangeRead = nil
            sessionsRead = nil
        }
    }

    /// Reads `range` for `person`, the read `id`, saying how far it has
    /// come once it has taken ``readingShowsAfter``.
    private func read(over range: Range, for person: Person, as id: UUID) async {
        let showing = Task { [weak self] in
            try await Task.sleep(for: Self.readingShowsAfter)
            guard let self, rangeRead?.id == id else { return }
            rangeRead?.isShown = true
            sessionsRead = sessionsReadSoFar
        }
        defer { showing.cancel() }
        let readAgain: @MainActor () -> Void = { [weak self] in self?.load(over: range) }
        await problems.attempt(.notRead("your progress"), beginAgain: readAgain) { [self] in
            do {
                let figures = try await readFigures(for: person, over: range, now: .now)
                // Cancelled past its last check, it shows nothing either.
                try Task.checkCancellation()
                shown = .read(figures)
            } catch is CancellationError {
                // A newer read or the screen gone: the newer read shows,
                // or nothing does, and the figures shown stay. The journal
                // ends only the reads of someone being removed, and their
                // screens have closed first (PersonSwitcher.remove).
            }
        }
    }

    /// Notes that the read under way has read `read`, shown once the read
    /// has taken long enough.
    private func noteRead(_ read: SessionsRead) {
        sessionsReadSoFar = read
        if rangeRead?.isShown == true { sessionsRead = read }
    }

    /// Everything Progress shows for `person` over `range`, read up to
    /// `now`.
    private func readFigures(
        for person: Person, over range: Range, now: Date
    ) async throws -> ProgressFigures {
        var figures = ProgressFigures(person: person.id, range: range, readAt: now)
        // The range's whole days, as its charts draw them; All, every day.
        let start =
            range.days == nil
            ? .distantPast
            : DayAxis(lastDays: range.days, dataDays: [], today: now, calendar: calendar)
                .domain.lowerBound
        let span = DateInterval(start: start, end: now)
        let sessions = try await readSessions(into: &figures, for: person, in: span)
        let practiced = try await journal.everyPracticeDay(of: person)
        figures.streak = Streak.days(practiced: practiced, today: DayNumber(now, in: calendar))
        let lessonDays = try journal.lessonDays(for: person, in: span, calendar: calendar)
        figures.lessons = lessonDays.count
        // Song places, read once for the groups and the chart's Can Play
        // days.
        let places = try journal.songPlaces(for: person)
        figures.songsByStatus = Self.byStatus(places.statuses)
        figures.tempo = try await readTempo(
            of: person, canPlay: places.canPlayDates, in: span, now: now)
        // Charting a decade's lines is a turn's work of its own.
        await Task.yield()
        figures.scaleStages = Self.scaleStages(
            try journal.scaleFacts(for: person, rules: PracticeRules()))
        try await readCardsAndQuiz(into: &figures, for: person, in: span)
        figures.changeDays = Self.changeDays(
            try await journal.changeHistoryAtLength(for: person, in: span), calendar: calendar)
        let hasDrilledAChange = try journal.hasDrilledAChange(for: person, before: now)
        await Task.yield()
        figures.paces = StepPace.counts(
            sessions.paced.map { ($0.plannedSeconds, $0.actualSeconds) })
        figures.bestTimes = bestSlots(of: sessions.itemReps)
        // A decade's reps in the grid are a turn's work of their own.
        await Task.yield()
        figures.measures = try await measuresOfGettingBetter(for: person, now: now)
        figures.firstComparison = Self.firstComparison(
            after: practiced.map { $0.start(in: calendar) }, now: now,
            measures: figures.measures, calendar: calendar)
        figures.hasNothingYet =
            figures.streak.longest == 0 && !hasDrilledAChange && figures.cards.boxes.isEmpty
            && figures.quizDays == 0 && figures.songsByStatus.isEmpty && figures.scaleStages.isEmpty
        figures.findings =
            Self.noticed(paced: sessions.paced, paces: figures.paces)
            + (try noticed(
                reps: sessions.reps, lessonDays: lessonDays.map { DayNumber($0, in: calendar) },
                for: person, in: span))
        return figures
    }

    /// `person`'s sessions in `span`, read a few at a time; their totals
    /// and charts into `figures`.
    private func readSessions(
        into figures: inout ProgressFigures, for person: Person, in span: DateInterval
    ) async throws -> RangeFigures {
        var sessions = RangeFigures(span: span, calendar: calendar)
        try await journal.readSliceBySlice(
            of: person, in: span, calendar: calendar,
            each: { [journal] in sessions.add($0, from: journal) },
            sessionsRead: { [weak self] in self?.noteRead($0) })
        let played = try journal.countedPlaySeconds(for: person, in: span, calendar: calendar)
        let minutes = Self.minutesByDay(sessions, playedSeconds: played, calendar: calendar)
        figures.feelingsByWeek = Self.feelings(
            of: sessions.feelings.map { ($0.day.start(in: calendar), $0.feeling) },
            calendar: calendar)
        figures.minutesPracticed = Int(minutes.map(\.practiced).reduce(0, +).rounded())
        figures.sessionCount = sessions.count
        figures.minutesByDay = minutes
        figures.cleanBySession = sessions.clean
        return sessions
    }

    /// Each day's minutes practiced, in `sessions` and the plays counted
    /// on it (`playedSeconds`), and planned, newest first, each day at its
    /// start in `calendar`.
    private static func minutesByDay(
        _ sessions: RangeFigures, playedSeconds: [DayNumber: Double], calendar: Calendar
    ) -> [DayMinutes] {
        Set(sessions.days.keys).union(playedSeconds.keys).sorted(by: >).map { day in
            let practiced = (sessions.days[day]?.seconds ?? 0) + (playedSeconds[day] ?? 0)
            return DayMinutes(
                day: day.start(in: calendar), practiced: practiced / 60,
                planned: Double(sessions.days[day]?.plannedMinutes ?? 0))
        }
    }

    /// The flash cards' boxes, how often they came up and how many were
    /// right the first time in `span`; the Daily Quiz's ratings each day
    /// in `span`, its standings now, and its days ever, into `figures`.
    /// Each read is a turn of its own, or a slice a turn: over All, years
    /// of answers held the main actor past the bar.
    private func readCardsAndQuiz(
        into figures: inout ProgressFigures, for person: Person, in span: DateInterval
    ) async throws {
        figures.cards = try Self.cardTally(of: person, in: journal)
        await Task.yield()
        let firstTimes = try await rightFirstTime(of: person, in: span)
        figures.cardsRightFirstTime =
            firstTimes.isEmpty ? nil : firstTimes.reduce(0, +) / Double(firstTimes.count)
        // The cards' sums and the quiz's first slice, a turn each: in one,
        // over a decade's All, they held the main actor past the bar.
        await Task.yield()
        let quiz = try await journal.quizRatings(
            of: person, from: DayNumber(span.start, in: calendar))
        figures.quizRatings = QuizRecords.ratingPoints(quiz.standings, calendar: calendar)
        figures.quizStandings = quiz.now
        figures.quizDays = quiz.dayCount
        await Task.yield()
    }

    /// `person`'s tempo chart over `interval`, as of `now`, from their
    /// day summaries, with when each song they can play came into Can
    /// play, charting the line charted now if it still has a day in the
    /// range.
    private func readTempo(
        of person: Person, canPlay: [SongID: Date], in interval: DateInterval, now: Date
    ) async throws -> TempoChart {
        let read = try await journal.tempoChartRead(
            of: person, from: interval.start, canPlay: canPlay, asOf: now,
            coldRunDaysToPass: PracticeRules().coldRunDaysToPass, calendar: calendar)
        return TempoChart(read, charting: figures.tempo.line, calendar: calendar)
    }

    /// Charts `line` from what was read, or the most recent line if it
    /// has no day in the range.
    func chart(_ line: TempoLine) {
        guard case .read(var figures) = shown else { return }
        figures.tempo = figures.tempo.charting(line, calendar: calendar)
        shown = .read(figures)
    }

}

/// Reading the journal's records into what the screen shows.
extension ProgressModel {
    /// How many songs have each status, statuses with none left out.
    private static func byStatus(
        _ statuses: [SongID: SongProgress.Status]
    ) -> [(SongProgress.Status, Int)] {
        SongProgress.Status.allCases.compactMap { status in
            let count = statuses.values.filter { $0 == status }.count
            return count > 0 ? (status, count) : nil
        }
    }

    /// Rated sessions, by their day, counted by week and feeling, weeks
    /// oldest first.
    static func feelings(
        of sessions: [(day: Date, feeling: PracticeSession.Feeling)], calendar: Calendar
    ) -> [WeekFeeling] {
        let rated = sessions.compactMap { session -> (Date, PracticeSession.Feeling)? in
            guard let week = calendar.dateInterval(of: .weekOfYear, for: session.day)?.start
            else { return nil }
            return (week, session.feeling)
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
    /// Reads the charted sections' songs' sections from the journal, once:
    /// where each charted section starts, for those that share a name with
    /// another of their song's (a found song's choruses are all "Chorus"),
    /// and the way back out from each to the whole song, for its note,
    /// through the sections it lies in, suggestions too, allowing for how
    /// late their edges are found, each named as a session's steps and
    /// the coach name it ("all of Chorus 2").
    func readSongSections() {
        let tempo = figures.tempo
        let lines = tempo.lines.filter { $0.sectionID != nil }
        let byName = Dictionary(grouping: lines) {
            [$0.song.folderName, tempo.sectionNames[$0] ?? ""]
        }
        let repeated = byName.values.filter { $0.count > 1 }.flatMap(\.self)
        let journal = journal
        problems.attempt(.notRead("your progress")) { [self] in
            let songs = try journal.sections(ofSongs: Set(lines.map(\.song)))
            // A suggestion's start is as found, which can differ by up to
            // half a bar from where the player shows it until the beats
            // are stored.
            let current = Dictionary(
                songs.values.flatMap(\.all).map { ($0.id, $0.start) },
                uniquingKeysWith: { first, _ in first })
            // A charted section since removed is read by its identity.
            let gone = Set(repeated.compactMap(\.sectionID).filter { current[$0] == nil })
            let retired = try gone.isEmpty ? [:] : journal.sections(withIDs: gone)
            sectionStarts = repeated.reduce(into: [:]) { starts, line in
                starts[line] = line.sectionID.flatMap { current[$0] ?? retired[$0]?.section.start }
            }
            waysOut = lines.reduce(into: [:]) { waysOut, line in
                guard let id = line.sectionID, let sections = songs[line.song] else { return }
                waysOut[line] = sections.suggestionsReaching(
                    edgesLateBy: SectionFinder.edgeLateSeconds
                ).numberedAsParts().wayOut(from: id)
            }
        }
    }
}

/// The figures shown, by name.
extension ProgressModel {
    /// The figures shown, or nothing read before a first read.
    var figures: ProgressFigures {
        guard case .read(let figures) = shown else { return unread }
        return figures
    }

    /// A figure shown, by name: `streak` is `figures.streak`. Before a
    /// first read, nothing read's: the page shows none of them then.
    subscript<Value>(dynamicMember keyPath: KeyPath<ProgressFigures, Value>) -> Value {
        figures[keyPath: keyPath]
    }

    /// The range the figures shown cover, or a first read will.
    var range: Range { figures.range }

    /// The days compared, "Dec 25–31" and "Nov 25–Dec 24": a student
    /// checks the figures against the charts below, whose "Last 30 Days"
    /// are other days than the 30 before the last 7. Nil past the days
    /// the journal keeps.
    var comparedDays: (recent: String, before: String)? {
        guard let spans = GettingBetterSpans(endingOn: figures.readAt, calendar: calendar) else {
            return nil
        }
        let said = { (span: DateInterval) in
            (span.start..<span.end.addingTimeInterval(-1)).formatted(.interval.month().day())
        }
        return (said(spans.recent), said(spans.before))
    }

    /// What a chart of the range's sessions says while it has none to
    /// draw: once the person has practiced, that the range had none,
    /// `none` and the range ("No steps finished in the last 7 days."), as
    /// explaining the chart to someone who has used it for years reads as
    /// a history lost; before then, or over All, `toStart`, what fills
    /// it.
    func emptyRange(_ none: String, toStart: String, then more: String = "") -> String {
        guard figures.streak.longest > 0, let said = range.said else { return toStart }
        return "\(none) in \(said)\(more)."
    }
}

extension ProgressModel {
    /// A chart's days: the range shown, ending the day it was read, or
    /// over All, every day from the first of `days`.
    func dayAxis(for days: [Date]) -> DayAxis {
        DayAxis(
            lastDays: figures.range.days, dataDays: days, today: figures.readAt,
            calendar: calendar)
    }
}

extension ProgressModel {
    /// A model for `library`'s person, its figures read, for previews.
    static func preview(
        _ library: PreviewLibrary, over range: Range = .lastThirtyDays
    ) async -> ProgressModel {
        let model = ProgressModel(
            for: library.person, journal: library.journal,
            problems: library.problems.owned(by: nil))
        model.choose(range)
        await model.reader?.value
        return model
    }
}

/// Everything Progress shows for one person over one range, read whole
/// before any of it shows; nothing read, as before a first read.
struct ProgressFigures {
    /// Whose figures they are; nil with no one to show.
    let person: UUID?
    /// The range they cover.
    let range: ProgressModel.Range
    /// The moment they were read up to: the charts' days end with its day.
    /// A write made while they were read, a slice at a time, may show in
    /// part (a session ended meanwhile may count in the streak but not in
    /// the range's figures); the next open or change of range reads it
    /// whole.
    let readAt: Date
    /// Whether the person has nothing at all to show yet, in any range:
    /// no practice day, minute of chord changes, card, quiz, song placed
    /// or scale begun.
    var hasNothingYet = false
    var measures: [ProgressModel.Measure] = []
    /// The day the first comparison comes, practicing each day, while no
    /// measure has a verdict and it is still to come: one line, where five
    /// rows each said "Not enough yet". Nil once the measures show.
    var firstComparison: Date?
    var minutesPracticed = 0
    var sessionCount = 0
    var streak = (current: 0, longest: 0)
    var lessons = 0
    var songsByStatus: [(SongProgress.Status, Int)] = []
    var minutesByDay: [ProgressModel.DayMinutes] = []
    var cleanBySession: [SessionClean] = []
    var paces: [StepPace: Int] = [:]
    var bestTimes: [ProgressModel.BestSlot] = []
    var feelingsByWeek: [ProgressModel.WeekFeeling] = []
    var findings: [String] = []
    /// The tempo chart: its lines, and the one charted with all it shows.
    var tempo = TempoChart.empty
    /// The most-drilled changes' best minute each day, at most four
    /// changes, so each line stays tellable apart.
    var changeDays: [ProgressModel.ChangeDay] = []
    /// Where the person's flash cards are now.
    var cards = ProgressModel.CardTally(boxes: [], reviews: 0)
    /// The average day's share of flash cards right the first time they
    /// came up, in the range; nil with none answered.
    var cardsRightFirstTime: Double?
    /// Each topic's Daily Quiz rating at the end of each quiz day in range.
    var quizRatings: [RatingPoint] = []
    /// Each topic's Daily Quiz rating now.
    var quizStandings: [QuizTopic: QuizStanding] = [:]
    /// Days with a Daily Quiz ever, in the range or not.
    var quizDays = 0
    /// How many scales of the scale path are at each stage.
    var scaleStages: [ProgressModel.Stage] = []
}
