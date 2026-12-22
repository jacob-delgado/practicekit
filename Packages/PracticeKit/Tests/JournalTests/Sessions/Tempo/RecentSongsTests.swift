import Foundation
import Journal
import PracticeVocabulary
import Testing

private let songA = SongID()
private let songB = SongID()
private let songC = SongID()

/// The songs a person practiced lately, read from their latest sessions
/// only: what Today's reviews play through, and where each was left off.
@MainActor
struct RecentSongsTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day: TimeInterval = 86_400

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    /// The start of day `days` after Monday.
    private static func dayStart(_ days: Int) -> Date { monday + Double(days) * day }

    /// A finished session of `person` on `song` on day `days`, a clean
    /// run of its song step at each of `tempos`.
    @discardableResult
    private static func practice(
        _ song: SongID, by person: Person, day days: Int, at tempos: [Int?] = [],
        in journal: Journal
    ) throws -> PracticeSession {
        let start = monday + Double(days) * day
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        for (minute, bpm) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), in: step,
                at: start + Double(minute + 1) * 60)
        }
        try journal.finish(session, at: start + 600, pausedSeconds: 0)
        return session
    }

    @Test func theSongsAreTheLatestSessionsNewestFirstEachOnceWithTheirLastTempo() throws {
        // Arrange: Sam's Song A at 80, Song B at 90, Song A at 84; one
        // never finished on Song C, Alex's on Song C, and Sam's on Song C
        // after the date asked
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80], in: journal)
        try Self.practice(songB, by: sam, day: 2, at: [90], in: journal)
        try Self.practice(songA, by: sam, day: 3, at: [84], in: journal)
        _ = try journal.startSession(
            for: sam, song: songC, steps: [(.song, 10)], at: Self.monday + 3.5 * Self.day,
            calendar: Self.calendar)
        try Self.practice(songC, by: alex, day: 3, at: [70], in: journal)
        try Self.practice(songC, by: sam, day: 5, at: [70], in: journal)

        // Act
        let recent = try journal.recentSongs(
            of: sam, before: Self.monday + 4 * Self.day, calendar: Self.calendar)

        // Assert
        #expect(
            recent == [
                RecentSong(song: songA, lastPlayed: DayTempo(day: Self.dayStart(3), bpm: 84)),
                RecentSong(song: songB, lastPlayed: DayTempo(day: Self.dayStart(2), bpm: 90)),
            ])
    }

    @Test func aSongsTempoIsItsLatestSessionsThatHasOne() throws {
        // Arrange: Song A at 80, then a session on it with no tempo
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80], in: journal)
        try Self.practice(songA, by: sam, day: 2, at: [nil], in: journal)

        // Act
        let recent = try journal.recentSongs(
            of: sam, before: Self.monday + 3 * Self.day, calendar: Self.calendar)

        // Assert
        #expect(
            recent == [
                RecentSong(song: songA, lastPlayed: DayTempo(day: Self.dayStart(1), bpm: 80))
            ])
    }

    @Test func onlyTheLatestSessionsAreRead() throws {
        // Arrange: Songs A, B and C in turn
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80], in: journal)
        try Self.practice(songB, by: sam, day: 2, at: [nil], in: journal)
        try Self.practice(songC, by: sam, day: 3, at: [70], in: journal)

        // Act
        let recent = try journal.recentSongs(
            of: sam, before: Self.monday + 4 * Self.day, sessions: 2)

        // Assert
        #expect(recent.map(\.song) == [songC, songB])
    }
}
