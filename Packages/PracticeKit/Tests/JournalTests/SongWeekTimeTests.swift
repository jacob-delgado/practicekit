import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// A song's time in a block's week: only what its steps were paced,
/// pauses left out.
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

    /// A step's span is only an upper bound on its time: a Stop asked
    /// while paused ends the session as of when it was asked, so the
    /// whole pause falls inside it.
    @Test func aSongStepStoppedAfterALongPauseAddsNoTimeToItsWeek() async throws {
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

        // Assert: the ten hours open aren't Song A's practice
        #expect(week.songs[songA]?.seconds == 0)
        #expect(week.songWorkedOnLongest == songB)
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
