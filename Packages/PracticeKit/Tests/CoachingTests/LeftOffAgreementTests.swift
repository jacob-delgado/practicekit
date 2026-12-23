import Coaching
import Foundation
import Journal
import PracticeVocabulary
import Testing

/// Where a song was left off, as Today reads it and as a session's start
/// reads it: one rule over the same 90 whole days, so the two never
/// disagree on a tempo held on the window's first day or the day before,
/// nor after a break.
@MainActor
struct LeftOffAgreementTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// Wednesday, December 9, 2026, 18:00 UTC.
    private static let now = Date(timeIntervalSince1970: 1_796_839_200)

    private let journal: Journal
    private let song = SongID()
    private let ana: Person

    init() throws {
        journal = try Journal(storage: .inMemory)
        try journal.begin(
            FoundSong(
                id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(song)
        ana = try journal.addPerson(named: "Ana", role: .student)
    }

    /// Held at 80 at 08:00 `daysAgo` days back, the morning of a day
    /// read in the evening; played once at 70 five days ago.
    @Test(arguments: [(89, 80), (90, 70)])
    func todayAndTheStartAgreeOnWhereTheSongWasLeftOff(daysAgo: Int, leftOffBPM: Int) throws {
        // Arrange
        try practice(at: 8, daysAgo: daysAgo, cleanAt: [0.8, 0.8, 0.8, 0.8, 0.8])
        try practice(at: 8, daysAgo: 5, cleanAt: [0.7])

        // Act
        let today = try todaysLeftOffBPM()
        let start = try startsLeftOffBPM()

        // Assert: one rule, one answer
        #expect(today == leftOffBPM)
        #expect(start == leftOffBPM)
    }

    /// 100 days ago, at 18:00, Ana held Harbor Road at 80 for 5 clean,
    /// then tried a few at 85 before the step's time ran out; she comes
    /// back now.
    @Test func afterABreakBothStartAtTheLastTempoHeldNeverOneOnlyTried() throws {
        // Arrange
        try practice(
            at: 18, daysAgo: 100,
            reps: Array(repeating: (true, 0.8), count: 5) + [
                (false, 0.85), (true, 0.85), (false, 0.85),
            ])

        // Act
        let today = try todaysLeftOffBPM()
        let start = try startsLeftOffBPM()

        // Assert
        #expect(today == 80)
        #expect(start == 80)
    }

    /// Held at 80 five days ago; then, two hours before now read in Los
    /// Angeles, 10:00 there, held at 90 and tried once at 95
    /// in Tokyo, where it was 01:00 the next day: a day after today's as
    /// Los Angeles counts them, west across the date line.
    @Test func aSittingOnADayAfterTodaysIsWhereBothLeftOff() throws {
        // Arrange
        try practice(at: 8, daysAgo: 5, cleanAt: Array(repeating: 0.8, count: 5))
        var tokyo = Self.calendar
        tokyo.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        var losAngeles = Self.calendar
        losAngeles.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let begun = Self.now - 2 * 3_600
        let session = try journal.startSession(
            for: ana, song: song, steps: [(.song, 10)], at: begun, calendar: tokyo)
        let step = try #require(session.orderedSteps.first)
        for (index, speed) in (Array(repeating: 0.9, count: 5) + [0.95]).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: speed), in: step,
                at: begun + Double(index + 1) * 60)
        }
        try journal.finish(session, at: begun + 1_200, pausedSeconds: 0)

        // Act
        let today = try todaysLeftOffBPM(in: losAngeles)
        let start = try startsLeftOffBPM(in: losAngeles)

        // Assert: the day after today's counts
        #expect(DayNumber(Self.now, in: losAngeles) < session.day)
        #expect(today == 90)
        #expect(start == 90)
    }

    /// A finished session of Ana's on the song at `hour` o'clock
    /// `daysAgo` days back, a rep a minute, each clean at its share of
    /// full speed in `cleanAt`.
    private func practice(at hour: Int, daysAgo: Int, cleanAt speeds: [Double]) throws {
        try practice(at: hour, daysAgo: daysAgo, reps: speeds.map { (true, $0) })
    }

    /// A finished session of Ana's on the song at `hour` o'clock
    /// `daysAgo` days back, a rep a minute, each clean or not at its share
    /// of full speed.
    private func practice(
        at hour: Int, daysAgo: Int, reps: [(clean: Bool, speed: Double)]
    ) throws {
        let dayStart = Self.calendar.startOfDay(for: Self.now)
        let day = try #require(Self.calendar.date(byAdding: .day, value: -daysAgo, to: dayStart))
        let start = day + Double(hour) * 3_600
        let session = try journal.startSession(
            for: ana, song: song, steps: [(.song, 10)], at: start, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        for (index, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.clean, coldRun: false, tempo: .song(speed: rep.speed), in: step,
                at: start + Double(index + 1) * 60)
        }
        try journal.finish(session, at: start + 1_200, pausedSeconds: 0)
    }

    /// Where Today has the song left off, as TodayModel reads it, days
    /// counted by `calendar`.
    private func todaysLeftOffBPM(in calendar: Calendar = Self.calendar) throws -> Int? {
        let recent = try #require(
            try journal.recentSongs(of: ana, before: Self.now, calendar: calendar).first)
        return try journal.leftOff(of: recent, for: ana, at: Self.now, calendar: calendar)?.bpm
    }

    /// Where a session's start has the song left off, as it reads what
    /// was practiced before, days counted by `calendar`.
    private func startsLeftOffBPM(in calendar: Calendar = Self.calendar) throws -> Int? {
        let history = try journal.songHistory(
            of: song, for: ana, asOf: Self.now, coldRunDaysToPass: 2, calendar: calendar)
        return SongPracticed(history).leftOff(on: Self.now, calendar: calendar)?.bpm
    }
}
