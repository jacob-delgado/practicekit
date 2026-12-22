import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// Where a song was left off, as Today reads it and as a session's start
/// reads it: one rule over the same 90 whole days, so the two never
/// disagree on a tempo held on the window's first day or the day before.
@MainActor
struct LeftOffAgreementTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// Wednesday, December 9, 2026, 18:00 UTC.
    private static let now = Date(timeIntervalSince1970: 1_796_839_200)

    /// Held at 80 at 08:00 `daysAgo` days back, the morning of a day
    /// read in the evening; played once at 70 five days ago.
    @Test(arguments: [(89, 80), (90, 70)])
    func todayAndTheStartAgreeOnWhereTheSongWasLeftOff(daysAgo: Int, leftOffBPM: Int) throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.begin(
            FoundSong(
                id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(song)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let dayStart = Self.calendar.startOfDay(for: Self.now)
        let heldDay = try #require(
            Self.calendar.date(byAdding: .day, value: -daysAgo, to: dayStart))
        for (start, speeds) in [
            (heldDay + 8 * 3_600, [0.8, 0.8, 0.8, 0.8, 0.8]),
            (dayStart - 5 * 86_400 + 8 * 3_600, [0.7]),
        ] {
            let session = try journal.startSession(
                for: ana, song: song, steps: [(.song, 10)], at: start)
            let step = try #require(session.orderedSteps.first)
            for (index, speed) in speeds.enumerated() {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(speed: speed), in: step,
                    at: start + Double(index + 1) * 60)
            }
            try journal.finish(session, at: start + 1_200, pausedSeconds: 0)
        }

        // Act: Today's recent songs, as TodayModel reads them
        let recent = try #require(try journal.recentSongs(of: ana, before: Self.now).first)
        let held = try journal.heldTempo(
            ofSong: song, for: ana, before: Self.now, inARow: 5, calendar: Self.calendar)
        let today = PracticeProgress.leftOffBPM(
            held: held.map { [($0.day, $0.bpm)] } ?? [], lastPlayedBPM: recent.lastTempoBPM,
            today: Self.now, calendar: Self.calendar)
        // Act: the session's start, as it reads what was practiced before
        let history = try journal.songHistory(
            of: song, for: ana, before: Self.now, inARow: 5, calendar: Self.calendar)
        let start = SongPracticed(
            held: history.lines.songs[song] ?? [], coldRuns: history.coldRuns,
            lastTempoBPM: history.lastTempoBPM
        ).leftOffBPM(on: Self.now, calendar: Self.calendar)

        // Assert: one rule, one answer
        #expect(today == leftOffBPM)
        #expect(start == leftOffBPM)
    }
}
