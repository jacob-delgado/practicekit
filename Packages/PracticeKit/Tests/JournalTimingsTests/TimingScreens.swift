import Foundation
import Journal
import PracticeVocabulary
import Reports

/// What each screen reads from the journal, call for call as the app
/// makes it (the file named on each), less the screen's own arithmetic on
/// what it read.
@MainActor
struct TimingScreens {
    /// A screen's reads, timed as one wait.
    struct Screen {
        let name: String
        let read: @MainActor (TimingScreens) async throws -> Turns
    }

    /// How long a screen's reads held the main actor: each turn's
    /// milliseconds, and in all.
    struct Turns {
        var each: [Double] = []
        var total: Double { each.reduce(0, +) }
        var longest: Double { each.max() ?? 0 }
    }

    static let inARow = 5
    static let blockWeeks = 12
    static let weeklyDays = 5

    let journal: Journal
    let person: Person
    let concentrated: SongID
    let noTempo: SongID
    let now = TimingSeed.now
    let calendar = TimingSeed.calendar

    /// Every screen timed, in the table's order.
    static let all: [Screen] = [
        Screen(name: "Today's refresh") { try $0.one { try $0.todayRefresh() } },
        Screen(name: "A session's start") { try $0.one { try $0.sessionStart() } },
        Screen(name: "A step passing") { try $0.one { try $0.stepPassing() } },
        Screen(name: "The tempo sheet") { try $0.one { try $0.tempoSheet() } },
        Screen(name: "A Journal month") { try $0.one { try $0.journalMonth() } },
        Screen(name: "Progress, 30 Days") { try await $0.progress(lastDays: 30) },
        Screen(name: "Progress, All") { try await $0.progress(lastDays: nil) },
        Screen(name: "A report's starting tempos") { try $0.one { try $0.report() } },
        Screen(name: "A library reload") { try $0.one { try $0.libraryReload() } },
        Screen(name: "Play and pause") { try $0.one { try $0.playAndPause() } },
    ]

    /// The scale path's histories (App/Sources/Scales/Journal+ScaleHistories.swift).
    func scaleHistories() throws {
        _ = try journal.scaleColdRuns(for: person)
        _ = try journal.scaleProgress(for: person)
    }

    /// `reads`, timed as one turn of the main actor.
    func one(_ reads: (Self) throws -> Void) throws -> Turns {
        let clock = ContinuousClock()
        return Turns(each: [JournalTimings.milliseconds(try clock.measure { try reads(self) })])
    }
}

/// Today (App/Sources/Today/TodayModel.swift, `refresh()`), with the
/// concentrated song chosen.
extension TimingScreens {
    func todayRefresh() throws {
        _ = try journal.goals(for: person, on: now)
        let today = calendar.startOfDay(for: now)
        for session in try journal.sessions(for: person, in: DateInterval(start: today, end: now)) {
            _ = journal.stretches(in: [session])
        }
        _ = try journal.pendingSuggestions(for: person)
        let week = calendar.dateInterval(of: .weekOfYear, for: now) ?? DateInterval()
        _ = try journal.practiceDays(for: person, in: week)
        _ = try journal.firstPracticeDay(of: person, before: now, calendar: calendar)
        _ = try journal.lessonDays(for: person, in: week, calendar: calendar)
        _ = try journal.scaleProgress(for: person)
        _ = try journal.theoryLessonsDone(for: person)
        try scaleHistories()
        let learnedAt = try journal.canPlayDates(for: person)
        for song in try journal.statuses(for: person).filter(\.value.canPlay).keys {
            _ = try journal.reviews(ofSong: song, for: person, since: learnedAt[song], before: now)
        }
        for recent in try journal.recentSongs(of: person, before: now) {
            _ = try journal.heldTempo(
                ofSong: recent.song, for: person, before: now, inARow: Self.inARow,
                calendar: calendar)
        }
        try checkProgress()
    }

    /// Today's chosen song: played earlier today, its lines, and whether
    /// it is stuck (`checkProgress(of:for:in:now:)`).
    private func checkProgress() throws {
        _ = try journal.hasPlayedColdRun(
            ofSong: concentrated, for: person, onDayOf: now, calendar: calendar)
        let history = try journal.sessions(for: person, onSong: concentrated, before: now)
        _ = journal.heldTempoLines(of: history, inARow: Self.inARow, calendar: calendar)
        let start = calendar.date(byAdding: .day, value: -90, to: now) ?? now
        let recent = history.filter { $0.startedAt >= start }
        _ = journal.stretches(in: recent)
        for session in recent {
            for step in session.orderedSteps { _ = step.orderedReps.map(\.isClean) }
        }
    }
}

/// A session's start (App/Sources/Session/Model/SessionModel.swift,
/// `init` and `readSongBefore()`), on the concentrated song with today's
/// review, and a step on it passing (`SessionModel+Ladder.swift`).
extension TimingScreens {
    func sessionStart() throws {
        _ = try journal.hasPlayedColdRun(ofSong: concentrated, for: person, onDayOf: now)
        try songBefore(concentrated)
        let reviewed = try learnedSong()
        try songBefore(reviewed)
        _ = try journal.reviews(
            ofSong: reviewed, for: person, since: try journal.canPlayDates(for: person)[reviewed],
            before: now)
    }

    /// `SongPracticed(of:for:in:before:inARow:)`.
    private func songBefore(_ song: SongID) throws {
        let sessions = try journal.sessions(for: person, onSong: song, before: now)
        _ = journal.heldTempoLines(of: sessions, inARow: Self.inARow).songs[song]
        _ = journal.coldRuns(of: sessions)[song]
        _ = sessions.compactMap(\.songTempoBPM).last
    }

    private func learnedSong() throws -> SongID {
        try journal.statuses(for: person).filter(\.value.canPlay).keys
            .min { $0.folderName < $1.folderName } ?? concentrated
    }

    /// `noteLadder()`'s `earlierBestDays(on:for:)`, for the whole song.
    func stepPassing() throws {
        let before = DateInterval(start: .distantPast, end: calendar.startOfDay(for: now))
        _ = try journal.heldTempoLines(
            for: person, in: before, inARow: Self.inARow, calendar: calendar
        ).days(of: TempoLine(song: concentrated, sectionID: nil))
    }

    /// The tempo sheet's open (`TempoCorrector.moves(ofSong:)`).
    func tempoSheet() throws {
        _ = try journal.bestCleanSpeed(ofSong: concentrated)
        _ = try journal.tempoValuesMoved(bySong: concentrated)
    }

    /// The player's time on the song, at each play and pause
    /// (App/Sources/Player/PlayerView.swift).
    func playAndPause() throws {
        _ = try journal.time(on: concentrated, for: person)
    }

    /// The Share Report sheet's report of the last week
    /// (`PracticeReport.make`).
    func report() throws {
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        _ = try PracticeReport.make(
            from: journal, for: person, in: DateInterval(start: weekAgo, end: now),
            cleanInARow: Self.inARow, calendar: calendar, at: now)
    }

    /// A library reload's journal read (App/Sources/Library/LibraryModel.swift),
    /// every song's folder found.
    func libraryReload() throws {
        let songs = try journal.songTitles().keys
        _ = try journal.syncSongs(Set(songs), scanStartedAt: now)
    }
}

/// The Journal page's month (App/Sources/Journal/JournalModel.swift,
/// `read(_:for:from:in:now:)`).
extension TimingScreens {
    func journalMonth() throws {
        let month = calendar.dateInterval(of: .month, for: now) ?? DateInterval()
        let days = try journal.days(for: person, in: month)
        let everything = DateInterval(start: .distantPast, end: .distantFuture)
        _ = try journal.quizAnswers(for: person, in: everything, calendar: calendar)
        _ = try journal.lessons(for: person, in: month, calendar: calendar)
        _ = try journal.lesson(on: now, for: person, calendar: calendar)
        _ = try journal.comments(for: person)
        _ = try journal.periodComments(for: person, in: month)
        for session in days.flatMap(\.sessions) {
            _ = try journal.help(in: session)
            _ = try journal.tallies(of: session)
        }
        _ = try journal.blockPosition(for: person, at: now, blockWeeks: Self.blockWeeks)
        _ = try journal.blockWeeks(
            for: person, at: now, blockWeeks: Self.blockWeeks, goalDays: Self.weeklyDays,
            inARow: Self.inARow)
        _ = try journal.gatePartPasses(for: person)
        _ = try journal.scaleColdRuns(for: person)
    }
}
