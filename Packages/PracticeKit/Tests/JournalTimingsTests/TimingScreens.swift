import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Reports

/// What each screen reads from the journal, call for call as the app
/// makes it (the file named on each), less the screen's own arithmetic on
/// what it read.
@MainActor
struct TimingScreens {
    /// A screen's reads, timed as one wait, for one person at one moment.
    struct Screen {
        let name: String
        let scene: Scene
        let read: @MainActor (TimingScreens) async throws -> Turns
    }

    /// How long a screen's reads held the main actor: each turn's
    /// milliseconds, and in all.
    struct Turns {
        var each: [Double] = []
        var total: Double { each.reduce(0, +) }
        var longest: Double { each.max() ?? 0 }
        /// Which turn was the longest, "3 of 140", so a turn over the bar
        /// names itself; nothing for a read of one turn.
        var longestPlace: String {
            guard each.count > 1, let index = each.indices.max(by: { each[$0] < each[$1] })
            else { return "" }
            return "\(index + 1) of \(each.count)"
        }
    }

    static let inARow = 5
    static let blockWeeks = 12
    static let weeklyDays = 5

    let journal: Journal
    let person: Person
    /// The song chosen on Today, and the session's.
    let song: SongID
    /// The song Today reviews next; nil with none learned.
    let reviewed: SongID?
    let now: Date
    let calendar = TimingSeed.calendar

    /// Every screen timed, in the table's order: Ana's at noon on the day
    /// timed, the writes that fold their days afresh, Sam's Today, their
    /// settings as someone chooses them, and the update of Ana's practice
    /// history, then of Sam's.
    static func all(_ shape: Shape) -> [Screen] {
        let (ana, sam) = (shape.ana, shape.sam)
        let today = { (scene: Scene) in
            Screen(name: "Today's refresh", scene: scene) {
                try await $0.todayRefresh()
            }
        }
        let start = { (name: String, scene: Scene) in
            Screen(name: name, scene: scene) {
                try $0.one { try $0.sessionStart() }
            }
        }
        return [today(ana)]
            + [
                Screen(name: "Today's refresh, short plans", scene: sam) {
                    try await $0.todayRefresh()
                },
                start("A session's start", ana),
            ] + [
                Screen(name: "A step passing", scene: ana) {
                    try $0.stepPassing()
                }
            ] + writes(ana) + [
                Screen(name: "The tempo sheet", scene: ana) {
                    try await $0.tempoSheet()
                },
                Screen(name: "A Journal month", scene: ana) {
                    try await $0.journalMonth()
                },
            ] + quizzes(ana) + [
                Screen(name: "Progress, 30 Days", scene: ana) {
                    try await $0.progress(lastDays: 30)
                },
                Screen(name: "Progress, All", scene: ana) {
                    try await $0.progress(lastDays: nil)
                },
                Screen(name: "A report's starting tempos", scene: ana) {
                    try $0.one { try $0.report() }
                },
                Screen(name: "A library reload", scene: ana) {
                    try $0.one { try $0.libraryReload() }
                },
                Screen(name: "Choosing someone", scene: ana) {
                    try $0.one { try $0.choosingSomeone() }
                },
            ] + player(ana) + rebuild(ana) + rebuild(sam, said: ", Sam")
    }

    /// The player's screens timed, in the table's order, for `scene`'s
    /// person and song.
    static func player(_ scene: Scene) -> [Screen] {
        [
            Screen(name: "The player's open", scene: scene) {
                try await $0.playerOpen()
            },
            Screen(name: "Play and pause", scene: scene) {
                try $0.one { try $0.playAndPause() }
            },
        ]
    }

    /// The scales as the scale path reads them, with the newest runs its
    /// checks weigh (App/Sources/Scales/Journal+ScaleFacts.swift).
    func scaleFacts() throws {
        _ = try journal.scaleFacts(for: person, newestRuns: ScaleHistory.runsWeighed())
    }

    /// `reads`, timed as one turn of the main actor.
    func one(_ reads: (Self) throws -> Void) throws -> Turns {
        let clock = ContinuousClock()
        return Turns(each: [JournalTimings.milliseconds(try clock.measure { try reads(self) })])
    }

    /// The turns `reads` held the main actor, each ended where it calls
    /// the `between` it is handed, which yields as the app's reads do.
    func turns(
        _ reads: @MainActor (_ between: @MainActor () async -> Void) async throws -> Void
    ) async throws -> Turns {
        let clock = ContinuousClock()
        var turns = Turns()
        var turnBegan = clock.now
        try await reads {
            turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
            await Task.yield()
            turnBegan = clock.now
        }
        turns.each.append(JournalTimings.milliseconds(clock.now - turnBegan))
        return turns
    }
}

/// What choosing someone reads of their settings as the switch builds,
/// beside Today's refresh, timed on its own: their preferences
/// (`PreferencesModel`), with the sound devices they chose, their pedals
/// and everyone else's, to say whose a press is
/// (App/Sources/Pedals/PedalsModel.swift, `use(person:)`), and their rigs
/// (App/Sources/Play/PlayModel.swift).
extension TimingScreens {
    func choosingSomeone() throws {
        _ = try journal.preferences(of: person)
        _ = try journal.pedals(of: person)
        _ = try journal.othersPedals(besides: person)
        _ = try journal.rigs(of: person)
    }
}

/// Today (App/Sources/Today/TodayModel.swift, `refresh()`), with the
/// scene's song chosen, in its turns (`TodayRead`): the goals, week and
/// scales; the learned songs' reviews; the recent songs, where each was
/// left off, and the goals checked; then the chosen song.
extension TimingScreens {
    func todayRefresh() async throws -> Turns {
        try await turns { between in
            _ = try journal.goals(for: person, on: now)
            _ = try journal.pendingSuggestions(for: person)
            let week = calendar.dateInterval(of: .weekOfYear, for: now) ?? DateInterval()
            _ = try journal.practiceDays(for: person, in: week)
            _ = try journal.firstPracticeDay(of: person, before: now, calendar: calendar)
            _ = try journal.lessonDays(for: person, in: week, calendar: calendar)
            try scaleFacts()
            _ = try journal.theoryLessonsDone(for: person)
            await between()
            _ = try journal.wholeReviews(of: person)
            await between()
            for recent in try journal.recentSongs(of: person, before: now, calendar: calendar) {
                _ = try journal.leftOff(of: recent, for: person, at: now, calendar: calendar)
            }
            try todaysPractice()
            await between()
            try checkProgress()
        }
    }

    /// Today's practice so far, as goals measure it
    /// (`TodayModel+Goals.swift`, `checkGoals`): each session's reps by
    /// what they worked on, and its time.
    private func todaysPractice() throws {
        let today = calendar.startOfDay(for: now)
        for session in try journal.sessions(for: person, in: DateInterval(start: today, end: now)) {
            _ = journal.stretches(in: [session])
            _ = session.practicedSeconds
        }
    }

    /// Today's chosen song: played earlier today, its lines, where it was
    /// left off and whether it is stuck, as
    /// `checkProgress(of:for:in:now:)` reads them.
    private func checkProgress() throws {
        _ = try journal.hasPlayedColdRun(
            ofSong: song, for: person, onDayOf: now, calendar: calendar)
        guard let recent = PracticeMethod.recentWindow(endingOn: DayNumber(now, in: calendar))
        else { return }
        let practice = try journal.recentPractice(
            ofSong: song, for: person, from: recent.lowerBound, calendar: calendar)
        _ = PracticeProgress.leftOff(
            held: (practice.lines.songs[song] ?? []).map { ($0.day, $0.bpm) },
            lastPlayed: practice.lastPlayed.map { ($0.day, $0.bpm) }, today: now,
            calendar: calendar)
        _ = SongMomentum(recent: practice, rules: PracticeRules())
    }
}

/// A session's start (App/Sources/Session/Model/SessionModel.swift,
/// `init` and `readSongBefore()`) on the scene's song with Today's next
/// review, and a step on it passing (`SessionModel+Ladder.swift`).
extension TimingScreens {
    /// The start's writes and reads, in the app's order: the session
    /// written, its scale step's model loaded, the first step entered,
    /// then what was practiced before.
    func sessionStart() throws {
        let session = try journal.startSession(
            for: person, song: song, steps: TimingSeed.sitting(reviewing: reviewed ?? song),
            at: now)
        try scaleModelLoad()
        if let first = session.orderedSteps.first { try journal.enter(first, at: now) }
        _ = try journal.hasPlayedColdRun(ofSong: song, for: person, onDayOf: now)
        _ = try songHistory(of: song)
        guard let reviewed else { return }
        _ = try songHistory(of: reviewed)
        _ = try journal.songReviews(of: reviewed, for: person)
    }

    /// `ScaleModel.load` (App/Sources/Scales/ScaleModel.swift), for the
    /// plan's scale step.
    private func scaleModelLoad() throws {
        try scaleFacts()
        _ = try journal.gatePartPasses(for: person)
        _ = try journal.theoryLessonsDone(for: person)
    }

    /// `readSongBefore()`'s read of the session's song, and a review's
    /// song's.
    private func songHistory(of song: SongID) throws -> SongHistory {
        try journal.songHistory(
            of: song, for: person, asOf: now,
            coldRunDaysToPass: PracticeRules().coldRunDaysToPass)
    }

    /// `noteLadder()` as a song step passes, after five clean runs at full
    /// speed: the step's lines from the session, and the song's earlier
    /// days from its day summaries. Only the ladder's part is timed.
    func stepPassing() throws -> Turns {
        let session = try journal.startSession(
            for: person, song: song, steps: TimingSeed.sitting(reviewing: reviewed ?? song),
            at: now)
        let songStep = session.orderedSteps[2]
        for run in 1...Self.inARow {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: 1), in: songStep,
                at: now.addingTimeInterval(Double(run) * 60))
        }
        return try one { screens in
            _ = screens.journal.heldTempoLines(
                of: [session], inARow: Self.inARow, calendar: screens.calendar)
            _ = try screens.journal.earlierDays(
                of: TempoLine(song: screens.song, sectionID: nil), for: screens.person,
                before: session.day, passedAtBPM: TimingSeed.fullSpeedBPM,
                passesCounted: PracticeRules().daysToTempoUp - 1, calendar: screens.calendar)
        }
    }

    /// The tempo sheet's count of what a correction moves, after it
    /// opens (`TempoCorrector.moves(ofSong:)`): each part a turn.
    func tempoSheet() async throws -> Turns {
        try await turns { between in
            _ = try await journal.tempoMoves(ofSong: song, between: between)
        }
    }

    /// The player's time on its song as it opens, a slice at a time
    /// (App/Sources/Library/Song/SongStatusModel.swift, `readTime`).
    func playerOpen() async throws -> Turns {
        try await turns { between in
            _ = try await journal.time(on: song, for: person, between: between)
        }
    }

    /// A Space press to play, then one to pause, after the player read
    /// the time held (App/Sources/Library/Song/SongStatusModel.swift,
    /// `recordPlay`): playing reads nothing; the pause keeps a play, which
    /// each window adds to the time it holds as it is told
    /// (`timeChanged`), reading nothing.
    func playAndPause() throws {
        try journal.recordPlay(of: song, for: person, from: now, seconds: 30)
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
/// `read(_:for:in:now:)`), in its three parts: the month's facts, its
/// sessions' step tallies a few sessions a turn, and the block's weeks a
/// few weeks a turn.
extension TimingScreens {
    func journalMonth() async throws -> Turns {
        try await turns { endTurn in try await journalMonth(endingTurnsWith: endTurn) }
    }

    /// The Journal page's three parts, `endTurn` between them.
    private func journalMonth(endingTurnsWith endTurn: () async -> Void) async throws {
        let month = calendar.dateInterval(of: .month, for: now) ?? DateInterval()
        let days = try journal.days(for: person, in: month)
        _ = try journal.quizAnswers(for: person, in: month, calendar: calendar)
        _ = try journal.lessons(for: person, in: month, calendar: calendar)
        _ = try journal.lesson(on: now, for: person, calendar: calendar)
        _ = try journal.comments(for: person)
        _ = try journal.periodComments(for: person, in: month)
        let sessions = days.flatMap(\.sessions)
        for session in sessions { _ = try journal.help(in: session) }
        _ = try journal.blockPosition(for: person, at: now, blockWeeks: Self.blockWeeks)
        _ = try journal.gatePartPasses(for: person)
        _ = try journal.scaleSlips(for: person)
        let ids = sessions.map(\.id)
        for part in stride(from: 0, to: ids.count, by: Journal.sessionsTalliedAPart) {
            await endTurn()
            let some = Array(ids[part..<min(part + Journal.sessionsTalliedAPart, ids.count)])
            _ = try journal.tallies(ofSessions: some, of: person, in: month)
        }
        await endTurn()
        _ = try await journal.blockWeeks(
            for: person, at: now, blockWeeks: Self.blockWeeks, goalDays: Self.weeklyDays,
            inARow: Self.inARow, between: endTurn)
    }
}
