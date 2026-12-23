import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// What the day summaries say of a day: each song's practice and runs
/// through in a person's ended sessions, and each section's speeds, as
/// the shipped readers of a history say them.
@MainActor
struct DaySummaryTests {
    private static var day: DayNumber { DaySummaryFixture.day }
    private static var noon: Date { DaySummaryFixture.noon }

    @Test func endingASessionSummarizesItsDayAsTheHistoryReads() throws {
        // Arrange: a clean cold run at 70, five clean at 80 and one at 85
        // over the song, then five clean at 60 over its verse
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = try journal.section("Verse", of: songA)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        let step = try #require(session.orderedSteps.first)
        var played = DaySummaryFixture.Reps(step: step, journal: journal)
        try played.rep(atBPM: 70, coldRun: true)
        try played.reps(atBPM: [80, 80, 80, 80, 80, 85])
        try played.reps(atBPM: [60, 60, 60, 60, 60], covering: .section(id: verse, name: "Verse"))

        // Act
        try DaySummaryFixture.end(session, in: journal)

        // Assert: the summaries
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        let songDay = SongDayKey(song: songA, day: Self.day)
        let verseDay = SectionDayKey(song: songA, section: verse, day: Self.day)
        #expect(
            summaries.songs == [
                songDay: SongDayFacts(
                    practiced: true, heldSpeed: 0.8, fastestSpeed: 0.85, bestSpeed: 0.85,
                    coldRun: DayColdRun(
                        speed: 0.7, isClean: true, isGuitarOff: false, isKeyShifted: false),
                    passed: true, lastSpeed: 0.6)
            ])
        #expect(
            summaries.sections == [
                verseDay: SectionDayFacts(heldSpeed: 0.6, fastestSpeed: 0.6, bestSpeed: 0.6)
            ])
        // Assert: the shipped readers of the history say the same
        let lines = try journal.heldTempoLines(
            for: sam, in: DaySummaryFixture.dayInterval, inARow: PracticeMethod.cleanInARow,
            calendar: DaySummaryFixture.calendar)
        let coldRuns = try journal.coldRuns(
            for: sam, in: DaySummaryFixture.dayInterval, calendar: DaySummaryFixture.calendar)
        #expect(lines.songs[songA]?.map(\.bpm) == [80])
        #expect(lines.sections[songA]?.first?.days.map(\.bpm) == [60])
        #expect(coldRuns[songA]?.map(\.bpm) == [70])
        #expect(coldRuns[songA]?.map(\.isClean) == [true])
        #expect(session.songTempoBPM == 60)
        #expect(try journal.invariantViolations() == [])
    }

    /// A read of the summaries runs in a context of its own, which holds
    /// only what is saved: read into the writing context, a long range's
    /// rows would stay there, and every save after would pay for each.
    @Test func aSummaryReadSeesOnlyWhatIsSaved() throws {
        // Arrange: a read armed to run as the session's end is about to
        // be saved
        let probe = QuizRecallTests.ReadBeforeSaving()
        let journal = try Journal.inMemory(knowing: songA, beforeSaving: { try probe.run() })
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        var played = DaySummaryFixture.Reps(
            step: try #require(session.orderedSteps.first), journal: journal)
        try played.rep(atBPM: 80)
        probe.read = {
            try !journal.daySummaries(of: sam, days: Self.day...Self.day).songs.isEmpty
        }

        // Act
        try DaySummaryFixture.end(session, in: journal)

        // Assert
        #expect(probe.saw == [false])
    }

    @Test func aReviewOfAnotherSongIsThatSongsDayRunThroughAlone() throws {
        // Arrange: Song A's session, whose one step reviews Song B, its
        // run through kept
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [SessionStep.Plan(step: .review, minutes: 10, item: .song(songB))],
            at: Self.noon, calendar: DaySummaryFixture.calendar)
        let review = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: review, at: Self.noon + 60)
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: Self.noon + 60, in: review)

        // Act
        try DaySummaryFixture.end(session, in: journal)

        // Assert: Song B ran through, and Song A, never played in its own
        // steps, has no day
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        #expect(
            summaries.songs == [
                SongDayKey(song: songB, day: Self.day): SongDayFacts(ranThrough: true)
            ])
        #expect(summaries.sections == [:])
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aSittingThatOnlyTunedSummarizesNoDay() throws {
        // Arrange: tuning, then the song never played
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.tune, 2), (.song, 10)], at: Self.noon,
            calendar: DaySummaryFixture.calendar)

        // Act: ended three minutes in, all of them tuning
        try journal.end(
            session, as: .stopped, at: Self.noon + 180,
            measured: .init(pausedSeconds: 0, tuningSeconds: 180, stepSeconds: [180, nil]))

        // Assert: no practice, as its practiced time says
        #expect(session.practicedSeconds == 0)
        #expect(try journal.daySummaries(of: sam, days: Self.day...Self.day) == DaySummaries())
        #expect(try journal.invariantViolations() == [])
    }

    /// A day of misses is a day practiced, with nothing clean to say; the
    /// last speed played is said when the misses kept one.
    @Test(arguments: [(nil, nil), (80, 0.8)] as [(Int?, Double?)])
    func aDayOfOnlyMissesIsPracticedAlone(bpm: Int?, lastSpeed: Double?) throws {
        // Arrange: six misses
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        var played = DaySummaryFixture.Reps(
            step: try #require(session.orderedSteps.first), journal: journal)
        try played.reps(atBPM: Array(repeating: bpm, count: 6), clean: false)

        // Act
        try DaySummaryFixture.end(session, in: journal)

        // Assert
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        #expect(
            summaries.songs == [
                SongDayKey(song: songA, day: Self.day): SongDayFacts(
                    practiced: true, lastSpeed: lastSpeed)
            ])
        #expect(summaries.sections == [:])
    }

    @Test func aSessionLeftOpenIsSummarizedAsItEnds() throws {
        // Arrange: five clean at 90, and the app quit
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try DaySummaryFixture.start(songA, for: sam, in: journal)
        var played = DaySummaryFixture.Reps(
            step: try #require(session.orderedSteps.first), journal: journal)
        try played.reps(atBPM: [90, 90, 90, 90, 90])

        // Act
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        #expect(
            summaries.songs[SongDayKey(song: songA, day: Self.day)]
                == SongDayFacts(
                    practiced: true, heldSpeed: 0.9, fastestSpeed: 0.9, bestSpeed: 0.9,
                    passed: true, lastSpeed: 0.9))
        #expect(try journal.invariantViolations() == [])
    }

    @Test func twoSessionsLeftOpenOnOneDayKeepOneSummaryForEachKey() throws {
        // Arrange: a morning held at 80 and an afternoon at 90 over the
        // song and its verse, both left open
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = try journal.section("Verse", of: songA)
        for (start, bpm) in [(Self.noon - 7_200, 80), (Self.noon, 90)] {
            let session = try DaySummaryFixture.start(songA, for: sam, in: journal, at: start)
            var played = DaySummaryFixture.Reps(
                step: try #require(session.orderedSteps.first), journal: journal)
            try played.reps(atBPM: Array(repeating: bpm, count: 5))
            try played.reps(
                atBPM: Array(repeating: bpm, count: 5),
                covering: .section(id: verse, name: "Verse"))
        }

        // Act: both ended in one write
        try journal.endUnfinishedSessions(startedBefore: Self.noon + 3_600)

        // Assert: one row for each key, the day's fastest held
        let summaries = try journal.daySummaries(of: sam, days: Self.day...Self.day)
        #expect(summaries.songs[SongDayKey(song: songA, day: Self.day)]?.heldSpeed == 0.9)
        #expect(
            summaries.sections[SectionDayKey(song: songA, section: verse, day: Self.day)]
                == SectionDayFacts(heldSpeed: 0.9, fastestSpeed: 0.9, bestSpeed: 0.9))
        #expect(try journal.invariantViolations() == [])
    }
}

/// The day, the sessions and the reps the day summaries' tests play.
@MainActor
enum DaySummaryFixture {
    /// Noon, UTC, on a day of these tests.
    static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// The calendar the sessions begin in.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The day the sessions count for.
    static var day: DayNumber { DayNumber(noon, in: calendar) }

    /// The day, as a shipped reader of the history asks for it.
    static var dayInterval: DateInterval {
        DateInterval(start: day.start(in: calendar), duration: 86_400)
    }

    /// `person`'s session on `song` at `date`, its one step the song.
    static func start(
        _ song: SongID, for person: Person, in journal: Journal, at date: Date = noon
    ) throws -> PracticeSession {
        try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: date, calendar: calendar)
    }

    /// Ends `session` as finished, ten minutes after it began.
    static func end(_ session: PracticeSession, in journal: Journal) throws {
        try journal.end(
            session, as: .finished, at: session.startedAt + 600,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [600]))
    }

    /// Reps played in one step, a second apart.
    @MainActor
    struct Reps {
        let step: SessionStep
        let journal: Journal
        private var played = 0

        init(step: SessionStep, journal: Journal) {
            self.step = step
            self.journal = journal
        }

        /// One rep at `bpm`, clean, warm unless `coldRun`, over the whole
        /// song unless `covering` says.
        mutating func rep(
            atBPM bpm: Int?, clean: Bool = true, coldRun: Bool = false,
            covering: RepCoverage = .wholeSong, over loop: RepLoop? = nil
        ) throws {
            played += 1
            try journal.recordRep(
                clean: clean, coldRun: coldRun, tempo: .song(atBPM: bpm), covering: covering,
                over: loop, in: step, at: step.session.startedAt + Double(played))
        }

        /// A rep at each of `bpms`, as ``rep(atBPM:clean:coldRun:covering:over:)``
        /// plays one.
        mutating func reps(
            atBPM bpms: [Int?], clean: Bool = true, covering: RepCoverage = .wholeSong,
            over loop: RepLoop? = nil
        ) throws {
            for bpm in bpms {
                try rep(atBPM: bpm, clean: clean, covering: covering, over: loop)
            }
        }
    }
}
