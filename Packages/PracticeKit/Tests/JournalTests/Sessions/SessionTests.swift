import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// Another song these tests name.
private let songB = SongID()

@MainActor
struct SessionTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func start(
        _ journal: Journal, _ person: Person, at date: Date
    ) throws -> PracticeSession {
        try journal.startSession(
            for: person, song: songA,
            steps: [(.tune, 1), (.song, 9)], at: date, calendar: calendar)
    }

    /// The day `date` falls on in UTC.
    private static func day(_ date: Date) -> DayNumber {
        DayNumber(date, in: calendar)
    }

    @Test func aSessionKeepsItsPlannedStepsInOrder() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let session = try Self.start(journal, sam, at: Self.monday)

        // Assert
        #expect(session.orderedSteps.map(\.step) == [.tune, .song])
        #expect(session.orderedSteps.map(\.plannedMinutes) == [1, 9])
    }

    @Test func practicedTimeLeavesOutPauses() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.start(journal, sam, at: Self.monday)

        // Act
        try journal.finish(session, at: Self.monday + 600, pausedSeconds: 120)

        // Assert
        #expect(session.practicedSeconds == 480)
    }

    @Test func everyRepIsKeptWithTheColdRunMarked() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try #require(try Self.start(journal, sam, at: Self.monday).orderedSteps.last)

        // Act
        try journal.recordRep(
            clean: false, coldRun: true, tempo: .song(atBPM: 80), in: step, at: Self.monday + 10)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: step, at: Self.monday + 20)

        // Assert
        #expect(step.orderedReps.map(\.isColdRun) == [true, false])
        #expect(step.orderedReps.map(\.isClean) == [false, true])
    }

    @Test func practiceDaysCountFinishedSessionsOnlyAndOnlyTheirOwner() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let day = 86_400.0
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 3_600), at: Self.monday + 3_900,
            pausedSeconds: 0)
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 2 * day),
            at: Self.monday + 2 * day + 300, pausedSeconds: 0)
        _ = try Self.start(journal, sam, at: Self.monday + 3 * day)
        try journal.finish(
            try Self.start(journal, alex, at: Self.monday + 4 * day),
            at: Self.monday + 4 * day + 60, pausedSeconds: 0)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: DateInterval(start: Self.monday, duration: 7 * day),
            calendar: Self.calendar)

        // Assert
        #expect(Set(days.keys) == [Self.day(Self.monday), Self.day(Self.monday + 2 * day)])
    }

    /// The first day is read as one row of each kind, however long the
    /// history: the earliest finished session, play counted as practice or
    /// lesson day, before the date asked.
    @Test(arguments: [(2, 3, 4), (3, 2, 4), (4, 3, 2)])
    func theFirstPracticeDayIsTheEarliestSessionPlayOrLesson(
        sessionDay: Int, playDay: Int, lessonDay: Int
    ) throws {
        // Arrange: Sam's finished session, counted play and lesson day on
        // those days; on day 1 a session never finished and a play not
        // counted; Alex's session on day 0; and Sam's next week, after
        // the date asked
        let day: TimeInterval = 86_400
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let at = { (days: Int) in Self.monday + Double(days) * day + 3_600 }
        try journal.finish(
            try Self.start(journal, sam, at: at(sessionDay)), at: at(sessionDay) + 600,
            pausedSeconds: 0)
        let play = try #require(
            try journal.recordPlay(
                of: songA, for: sam, from: at(playDay), seconds: 900, calendar: Self.calendar))
        try journal.countAsPractice(play)
        try journal.setLessonDay(true, on: at(lessonDay), for: sam, calendar: Self.calendar)
        _ = try Self.start(journal, sam, at: at(1))
        try journal.recordPlay(
            of: songA, for: sam, from: at(1), seconds: 900, calendar: Self.calendar)
        try journal.finish(
            try Self.start(journal, alex, at: at(0)), at: at(0) + 600, pausedSeconds: 0)

        // Act
        let first = try journal.firstPracticeDay(
            of: sam, before: Self.monday + 5 * day, calendar: Self.calendar)

        // Assert
        #expect(first == Self.day(Self.monday + 2 * day))
        #expect(
            try journal.firstPracticeDay(
                of: sam, before: Self.monday + 2 * day,
                calendar: Self.calendar) == nil)
    }

    /// A session's start reads one song's history, never the person's
    /// whole.
    @Test func aSongsSessionsAreThePersonsFinishedOnesOnItBeforeTheDate() throws {
        // Arrange: Sam's sessions on Song A on days 1 and 3, one on Song B
        // and one never finished on day 2, Alex's on Song A, and Sam's on
        // Song A on day 5, after the date asked
        let day: TimeInterval = 86_400
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        func finished(_ person: Person, on song: SongID, day days: Int) throws -> PracticeSession {
            let start = Self.monday + Double(days) * day
            let session = try journal.startSession(
                for: person, song: song, steps: [(.song, 10)], at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
            return session
        }
        let first = try finished(sam, on: songA, day: 1)
        let second = try finished(sam, on: songA, day: 3)
        _ = try finished(sam, on: songB, day: 2)
        _ = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: Self.monday + 2 * day)
        _ = try finished(alex, on: songA, day: 2)
        _ = try finished(sam, on: songA, day: 5)

        // Act
        let sessions = try journal.sessions(
            for: sam, onSong: songA,
            in: DateInterval(start: .distantPast, end: Self.monday + 4 * day))

        // Assert
        #expect(sessions.map(\.id) == [first.id, second.id])
    }

    @Test func fiveMinutesMakeAShortPracticeDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 3_600), at: Self.monday + 3_900,
            pausedSeconds: 0)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: DateInterval(start: Self.monday, duration: 86_400),
            calendar: Self.calendar)

        // Assert
        #expect(days == [Self.day(Self.monday): .short])
    }

    @Test func aLessonDayIsAFullPracticeDay() throws {
        // Arrange: a lesson on Tuesday with no practice, and one on
        // Wednesday after five minutes of practice
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let day = 86_400.0
        try journal.setLessonDay(true, on: Self.monday + day, for: sam, calendar: Self.calendar)
        try journal.finish(
            try Self.start(journal, sam, at: Self.monday + 2 * day),
            at: Self.monday + 2 * day + 300,
            pausedSeconds: 0)
        try journal.setLessonDay(true, on: Self.monday + 2 * day, for: sam, calendar: Self.calendar)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: DateInterval(start: Self.monday, duration: 7 * day),
            calendar: Self.calendar)

        // Assert
        #expect(
            days == [Self.day(Self.monday + day): .full, Self.day(Self.monday + 2 * day): .full])
    }

    @Test func removingAPersonRemovesTheirSessionsStepsAndRepsAlone() async throws {
        // Arrange: a session each, each with a rep
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            let session = try Self.start(journal, person, at: Self.monday)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .played(atBPM: 80, in: step), in: step,
                at: Self.monday + 30)
            try journal.finish(session, at: Self.monday + 60, pausedSeconds: 0)
        }
        let stepsEach = try #require(try journal.rowCounts()["SessionStep"]) / 2

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone remain
        #expect(try journal.rowCounts()["PracticeSession"] == 1)
        #expect(try journal.rowCounts()["SessionStep"] == stepsEach)
        #expect(try journal.rowCounts()["RepRecord"] == 1)
        #expect(try journal.people().map(\.id) == [alex.id])
    }

    @Test func aStepKeepsItsFirstStartAndLastLeave() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try #require(try Self.start(journal, sam, at: Self.monday).orderedSteps.first)

        // Act: enter, leave, come back, leave again
        try journal.enter(step, at: Self.monday + 10)
        try journal.leave(step, at: Self.monday + 60)
        try journal.enter(step, at: Self.monday + 100)
        try journal.leave(step, at: Self.monday + 150)

        // Assert
        #expect(step.startedAt == Self.monday + 10)
        #expect(step.endedAt == Self.monday + 150)
    }

    @Test func aSessionIsRatedWithAFeelingAndANote() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.start(journal, sam, at: Self.monday)

        // Act
        try journal.rate(session, feeling: .tooEasy, note: "Chorus change is clean now")

        // Assert
        #expect(session.feeling == .tooEasy)
        #expect(session.note == "Chorus change is clean now")
    }
}
