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

    /// Where Today has the song left off, as TodayModel reads it.
    private func todaysLeftOffBPM() throws -> Int? {
        let recent = try #require(
            try journal.recentSongs(of: ana, before: Self.now, calendar: Self.calendar).first)
        return try journal.leftOff(
            of: recent, for: ana, at: Self.now, inARow: 5, calendar: Self.calendar)?.bpm
    }

    /// Where a session's start has the song left off, as it reads what
    /// was practiced before.
    private func startsLeftOffBPM() throws -> Int? {
        let history = try journal.songHistory(
            of: song, for: ana, before: Self.now, inARow: 5, calendar: Self.calendar)
        return SongPracticed(of: song, history).leftOff(on: Self.now, calendar: Self.calendar)?
            .bpm
    }
}
