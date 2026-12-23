import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Theory

/// What Today reads of a person before it shows any of it, a part at a
/// time, each part a turn of the main actor (``TodayModel/refresh()``):
/// read whole, it took over 100 ms on the timed decade's cold file.
@MainActor
struct TodayRead {
    let goals: [Goal]
    let suggestions: [ReportSuggestion]
    /// The start of the day it was read on.
    let today: Date
    let week: PracticeWeek
    let lessonDays: Set<Date>
    let scalesPassed: Set<String>
    let modesStillToDo: String?
    let pathScale: ScaleStep?
    let isPathReview: Bool
    private(set) var learnedSongs: [ReviewTarget.LearnedSong] = []
    private(set) var recentSongs: [SongID] = []
    private(set) var leftOffTempos: [SongID: Int] = [:]

    /// The first part: `person`'s goals, suggestions, week and scale path
    /// as of `now`, as `calendar` counts days, with `rules`.
    init(
        of person: Person, in journal: Journal, now: Date, rules: PracticeRules,
        calendar: Calendar
    ) throws {
        goals = try journal.goals(for: person, on: now)
        suggestions = try journal.pendingSuggestions(for: person)
        today = calendar.startOfDay(for: now)
        let interval =
            calendar.dateInterval(of: .weekOfYear, for: now)
            ?? DateInterval(start: today, duration: 0)
        week = PracticeWeek(
            days: (0..<7).compactMap {
                calendar.date(byAdding: .day, value: $0, to: interval.start)
            },
            practice: Dictionary(
                uniqueKeysWithValues: try journal.practiceDays(
                    for: person, in: interval, calendar: calendar
                ).map { ($0.key.start(in: calendar), $0.value) }),
            firstPracticeDay: try journal.firstPracticeDay(
                of: person, before: now, calendar: calendar)?.start(in: calendar),
            today: today)
        lessonDays = try journal.lessonDays(for: person, in: interval, calendar: calendar)
        let scales = try journal.scaleFacts(for: person, rules: rules)
        scalesPassed = scales.passed
        modesStillToDo = TheoryLesson.modesStillToDo(
            done: try journal.theoryLessonsDone(for: person), passedScales: scalesPassed)
        let day = ScalePath.forDay(scales.histories, on: now, rules: rules)
        pathScale = day?.step
        if case .review = day { isPathReview = true } else { isPathReview = false }
    }

    /// The second part: the songs `person` can play, as the reviews weigh
    /// them.
    mutating func readLearnedSongs(of person: Person, in journal: Journal) throws {
        learnedSongs = try TodayModel.learnedSongs(of: person, in: journal)
    }

    /// The third part: the songs of `person`'s latest sessions, and where
    /// each was left off as of `now`.
    mutating func readRecentSongs(
        of person: Person, in journal: Journal, now: Date, calendar: Calendar
    ) throws {
        let recent = try journal.recentSongs(of: person, before: now, calendar: calendar)
        recentSongs = recent.map(\.song)
        leftOffTempos = try recent.reduce(into: [:]) { tempos, recent in
            tempos[recent.song] =
                try journal.leftOff(of: recent, for: person, at: now, calendar: calendar)?.bpm
        }
    }
}
