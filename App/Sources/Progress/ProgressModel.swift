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

    /// A measure of getting better: its verdict and what it is built from.
    struct Measure: Identifiable {
        let name: String
        let trend: Trend
        let evidence: String
        var id: String { name }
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
        var id: String { "\(weekday)-\(part.rawValue)" }
    }

    var range = Range.month
    private(set) var measures: [Measure] = []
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
    /// The songs with a clean tempo in the range, by path, most recent first.
    private(set) var tempoSongs: [String] = []
    /// The song whose best clean tempo is charted; the most recent by default.
    var tempoSong: String?
    /// That song's best clean tempo each day.
    private(set) var bestTempos: [DayTempo] = []
    /// The most-drilled changes' best minute each day, at most four
    /// changes, so each line stays tellable apart.
    private(set) var changeDays: [ChangeDay] = []
    /// Where the person's flash cards are now.
    private(set) var cards = CardTally(boxes: [], reviews: 0)
    /// Each topic's Daily Quiz rating at the end of each quiz day in range.
    private(set) var quizRatings: [RatingPoint] = []
    /// Each topic's Daily Quiz rating now.
    private(set) var quizStandings: [QuizTopic: QuizStanding] = [:]
    /// How many scales of the scale path are at each stage.
    private(set) var scaleStages: [Stage] = []
    let journal: Journal?
    private let problems: LibraryProblems
    let calendar = Calendar.current

    init(journal: Journal?, problems: LibraryProblems) {
        self.journal = journal
        self.problems = problems
    }

    /// Reads everything again for `person`, up to now.
    func refresh(for person: Person?) {
        guard let journal, let person else { return }
        problems.attempt(.notRead("your progress")) { [self] in
            try load(for: person, from: journal, now: .now)
        }
    }

    /// Reads everything for `person` up to `now`.
    private func load(for person: Person, from journal: Journal, now: Date) throws {
        let all = DateInterval(start: .distantPast, end: now)
        let start =
            range.days.flatMap { calendar.date(byAdding: .day, value: -$0, to: now) }
            ?? .distantPast
        let span = DateInterval(start: start, end: now)
        let days = try journal.days(for: person, in: span)
        let sessions = days.flatMap(\.sessions)
        feelingsByWeek = Self.feelings(of: sessions, calendar: calendar)
        minutesPracticed = Int((days.map(\.practicedSeconds).reduce(0, +) / 60).rounded())
        sessionCount = sessions.count
        streak = Streak.days(
            practiced: Set(try journal.practiceDays(for: person, in: all).keys), today: now,
            calendar: calendar)
        let lessonDays = try journal.lessonDays(for: person, in: span)
        lessons = lessonDays.count
        songsByStatus = Self.byStatus(try journal.statuses(for: person))
        try refreshTempo(sessions, for: person, in: span)
        scaleStages = Self.scaleStages(try journal.scaleProgress(for: person))
        cards = Self.cardTally(Array(try journal.cardReviews(for: person).values))
        let quiz = try QuizRecords.all(in: journal, for: person)
        quizRatings = QuizRecords.ratingPoints(quiz, from: start)
        quizStandings = QuizRating.standings(from: quiz)
        changeDays = Self.changeDays(
            try journal.changeHistory(for: person, in: span), calendar: calendar)
        minutesByDay = days.map { day in
            DayMinutes(
                day: day.day, practiced: day.practicedSeconds / 60,
                planned: Double(day.sessions.map(\.plannedMinutes).reduce(0, +)))
        }
        cleanBySession = sessions.compactMap { session in
            let reps = Self.reps(in: session).filter { !$0.isColdRun }
            guard !reps.isEmpty else { return nil }
            return SessionClean(
                date: session.startedAt,
                share: Double(reps.filter(\.isClean).count) / Double(reps.count))
        }
        let times = try journal.stepTimes(for: person)
        paces = StepPace.counts(times.map { ($0.plannedSeconds, $0.actualSeconds) })
        let grid = BestTimes.grid(
            sessions.flatMap(Self.reps).filter { !$0.isColdRun }
                .map { BestTimes.Rep(at: $0.playedAt, isClean: $0.isClean) }, calendar: calendar)
        bestTimes = grid.flatMap { weekday, slots in
            slots.map { BestSlot(weekday: weekday, part: $0.key, share: $0.value) }
        }
        measures = try measuresOfGettingBetter(for: person, now: now)
        findings =
            noticed(times: times)
            + (try noticed(sessions: sessions, lessonDays: Array(lessonDays), for: person, in: span))
    }

    static func reps(in session: PracticeSession) -> [RepRecord] {
        session.orderedSteps.flatMap(\.orderedReps)
    }

    /// The last 7 days against the 30 before them, whatever the range shown.
    private func measuresOfGettingBetter(for person: Person, now: Date) throws -> [Measure] {
        guard let journal,
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
            let monthBefore = calendar.date(byAdding: .day, value: -37, to: now)
        else { return [] }
        let recent = try journal.sessions(for: person, in: DateInterval(start: weekAgo, end: now))
        let before = try journal.sessions(
            for: person, in: DateInterval(start: monthBefore, end: weekAgo))
        func clean(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                let reps = Self.reps(in: session).filter { !$0.isColdRun }
                return reps.isEmpty
                    ? nil : Double(reps.filter(\.isClean).count) / Double(reps.count)
            }
        }
        func coldRuns(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                Self.reps(in: session).first(where: \.isColdRun).map { $0.isClean ? 1 : 0 }
            }
        }
        let drills = try journal.container.mainContext.fetch(FetchDescriptor<ChangeDrill>())
        let mine = drills.filter { $0.personID == person.id }
        let changesRecent = mine.filter { $0.at >= weekAgo }.map { Double($0.count) }
        let changesBefore = mine.filter { $0.at >= monthBefore && $0.at < weekAgo }.map {
            Double($0.count)
        }
        return [
            Measure(
                name: "Clean reps", trend: .compare(recent: clean(recent), before: clean(before)),
                evidence:
                    "Share of reps played clean, from \(clean(recent).count) recent and \(clean(before).count) earlier sessions."
            ),
            Measure(
                name: "Cold runs clean",
                trend: .compare(recent: coldRuns(recent), before: coldRuns(before)),
                evidence:
                    "First tries before warming up, from \(coldRuns(recent).count) recent and \(coldRuns(before).count) earlier sessions."
            ),
            Measure(
                name: "Chord changes per minute",
                trend: .compare(recent: changesRecent, before: changesBefore),
                evidence:
                    "One-minute drills, \(changesRecent.count) recent and \(changesBefore.count) earlier."
            ),
        ]
    }

    /// Plain findings, each with its evidence; none where the data is thin.
    private func noticed(times: [StepTime]) -> [String] {
        var found: [String] = []
        let total = paces.values.reduce(0, +)
        if total >= 10, let over = paces[.over], over > 0 {
            let byKind = Dictionary(
                grouping: times.filter {
                    StepPace.of(planned: $0.plannedSeconds, actual: $0.actualSeconds) == .over
                },
                by: \.kind)
            let most = byKind.max { $0.value.count < $1.value.count }?.key
            let name = most.flatMap(StepKind.init(rawValue:))?.title.lowercased()
            found.append(
                "\(over) of \(total) steps ran over their time\(name.map { ", most often \($0)" } ?? "")."
            )
        }
        if let best = bestTimes.filter({ _ in bestTimes.count >= 3 }).max(by: {
            $0.share < $1.share
        }) {
            let weekday = calendar.weekdaySymbols[best.weekday - 1]
            found.append(
                "Your cleanest reps come on \(weekday) \(Self.name(best.part)): \(Int((best.share * 100).rounded()))% clean."
            )
        }
        return found
    }

    /// The songs with a tempo, and the chosen one's best clean tempo a day.
    private func refreshTempo(
        _ sessions: [PracticeSession], for person: Person, in interval: DateInterval
    ) throws {
        guard let journal else { return }
        tempoSongs = Self.songsWithTempo(sessions)
        if tempoSong.map(tempoSongs.contains) != true { tempoSong = tempoSongs.first }
        bestTempos =
            try tempoSong.map {
                try journal.bestCleanTempos(on: $0, for: person, in: interval, calendar: calendar)
            } ?? []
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

    /// The songs with a clean rep at a known tempo, most recently played first.
    private static func songsWithTempo(_ sessions: [PracticeSession]) -> [String] {
        var seen: Set<String> = []
        return sessions.reversed().compactMap { session in
            guard let path = session.songPath, !seen.contains(path),
                reps(in: session).contains(where: { $0.isClean && $0.tempoBPM != nil })
            else { return nil }
            seen.insert(path)
            return path
        }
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
