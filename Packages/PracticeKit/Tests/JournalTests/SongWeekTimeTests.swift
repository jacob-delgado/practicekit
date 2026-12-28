import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// A song's time in a block's week: what its steps were paced, pauses
/// left out, and for the step a stopped or quit session was cut short
/// on, the session's practiced time the paced steps leave, at most its
/// span.
@MainActor
struct SongWeekTimeTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let start = monday + 3_600

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The week `journal` keeps for `person`, the block's first.
    private static func week(in journal: Journal, of person: Person) async throws -> BlockWeek {
        try #require(
            try await journal.blockWeeks(
                for: person, at: monday, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: calendar
            ).first)
    }

    /// A session on `song` at `date`, its one song step open `minutes`,
    /// ended as `ending`, paused `pausedSeconds` and paced as
    /// `stepSeconds` says.
    private static func practice(
        _ journal: Journal, _ person: Person, song: SongID = songA, at date: Date,
        minutes: Double, ending: PracticeSession.Ending = .finished, pausedSeconds: Double = 0,
        stepSeconds: Double?
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: date, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: date)
        try journal.leave(step, at: date + minutes * 60)
        try journal.end(
            session, as: ending, at: date + minutes * 60,
            measured: .init(
                pausedSeconds: pausedSeconds, tuningSeconds: 0, stepSeconds: [stepSeconds]))
    }

    @Test func aSongsTimeIsTheTimeInItsStepsPausesLeftOut() async throws {
        // Arrange: Song A's step open half an hour, 25 minutes of it paused
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, at: Self.start, minutes: 30, pausedSeconds: 1_500, stepSeconds: 300)

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: the five minutes played, not the half hour open
        #expect(week.songs[songA]?.seconds == 300)
    }

    /// A Stop asked while paused ends the session as of when it was
    /// asked, so the whole pause falls inside the step's span, which
    /// can't be its time: the session's practiced time, pauses left out,
    /// is (#577).
    @Test func aSongStepStoppedAfterALongPauseCountsTheTimePlayedInIt() async throws {
        // Arrange: Song A 40 seconds in, paused overnight, then stopped,
        // its step unpaced; then Song B, its ten minutes paced
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, at: Self.start, minutes: 600, ending: .stopped,
            pausedSeconds: 35_960, stepSeconds: nil)
        try Self.practice(
            journal, sam, song: songB, at: Self.start + 39_600, minutes: 10, stepSeconds: 600)

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: the 40 seconds played, not the ten hours open, nor none
        #expect(week.songs[songA]?.seconds == 40)
        #expect(week.songWorkedOnLongest == songB)
    }

    /// The step a session was stopped on counts what the steps paced
    /// before it leave of the session's practiced time, never more than
    /// its own span, and a step passed through before it, unpaced, adds
    /// nothing of its own.
    @Test func aStoppedSessionsLastStepCountsItsShareAtMostItsSpan() async throws {
        // Arrange: the song 5 minutes, unpaced as if passed through, then
        // eyes closed a minute and stopped: 6 minutes practiced, none paced
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 6), (.eyesClosed, 2)], at: Self.start,
            calendar: Self.calendar)
        let (song, eyesClosed) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: Self.start)
        try journal.leave(song, at: Self.start + 300)
        try journal.enter(eyesClosed, at: Self.start + 300)
        try journal.leave(eyesClosed, at: Self.start + 360)
        try journal.end(
            session, as: .stopped, at: Self.start + 360,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [nil, nil]))

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: eyes closed's minute, not the 6 the paced steps leave
        #expect(week.songs[songA]?.seconds == 60)
    }

    @Test func aStoppedSessionsLastStepCountsWhatThePacedStepsLeave() async throws {
        // Arrange: the song 6 minutes, paced, then eyes closed 2 minutes,
        // 30 seconds of them paused, and stopped
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 6), (.eyesClosed, 2)], at: Self.start,
            calendar: Self.calendar)
        let (song, eyesClosed) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: Self.start)
        try journal.leave(song, at: Self.start + 360)
        try journal.enter(eyesClosed, at: Self.start + 360)
        try journal.leave(eyesClosed, at: Self.start + 480)
        try journal.end(
            session, as: .stopped, at: Self.start + 480,
            measured: .init(pausedSeconds: 30, tuningSeconds: 0, stepSeconds: [360, nil]))

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: 6 minutes and the 90 seconds played in eyes closed
        #expect(week.songs[songA]?.seconds == 450)
    }

    /// A Quit, the session's window closing or its person removed ends
    /// the session as interrupted, leaving the step on as it ends and
    /// keeping the pauses, as a Stop does: its step counts the same.
    @Test func aSongStepQuitAfterAPauseCountsTheTimePlayedInIt() async throws {
        // Arrange: Song A's step open 20 minutes, 15 of them paused, then
        // quit, its step unpaced
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, at: Self.start, minutes: 20, ending: .interrupted,
            pausedSeconds: 900, stepSeconds: nil)

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: the five minutes played, not the 20 open, nor none
        #expect(week.songs[songA]?.seconds == 300)
    }

    /// A crashed session ends at the last thing it kept, and a step left
    /// as the next was entered, the moment before the crash, ends then
    /// too; but its pauses weren't kept, so none of its steps counts.
    @Test func aSongStepLeftJustBeforeTheAppCrashedAddsNoTimeToItsWeek() async throws {
        // Arrange: the song 6 minutes, then eyes closed entered as the app
        // crashed, the session ended at the next launch
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 6), (.eyesClosed, 2)], at: Self.start,
            calendar: Self.calendar)
        let (song, eyesClosed) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: Self.start)
        try journal.leave(song, at: Self.start + 360)
        try journal.enter(eyesClosed, at: Self.start + 360)
        try journal.endUnfinishedSessions(startedBefore: Self.start + 7_200)

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: the song's step left as the session ended, yet nothing
        #expect(song.endedAt == session.endedAt)
        #expect(week.songs[songA]?.seconds == 0)
    }

    /// A step entered again forgets its last leaving, so the step a
    /// crashed session was on spans to the session's end, the other
    /// steps' time with it.
    @Test func aSongStepComeBackToAsTheAppCrashedAddsNoTimeToItsWeek() async throws {
        // Arrange: the song 6 minutes, eyes closed 2, back to the song as
        // the app crashed, the session ended at the next launch
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 6), (.eyesClosed, 2)], at: Self.start,
            calendar: Self.calendar)
        let (song, eyesClosed) = (session.orderedSteps[0], session.orderedSteps[1])
        try journal.enter(song, at: Self.start)
        try journal.leave(song, at: Self.start + 360)
        try journal.enter(eyesClosed, at: Self.start + 360)
        try journal.leave(eyesClosed, at: Self.start + 480)
        try journal.enter(song, at: Self.start + 480)
        try journal.endUnfinishedSessions(startedBefore: Self.start + 7_200)

        // Act
        let week = try await Self.week(in: journal, of: sam)

        // Assert: none of it paced, so none of it counted, not 600 seconds
        // from a session of 480
        #expect(week.songs[songA]?.seconds == 0)
    }
}
