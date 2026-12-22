import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()
/// The song "Song C" names in these tests.
private let songC = SongID()

@MainActor
struct PlayTimeTests {
    /// 2026-12-04 00:00 UTC.
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)
    /// The day of `start`, in UTC.
    private static let day = DateInterval(start: start, duration: 86_400)

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test func freePlayIsPlayingNotAPracticeDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: twenty minutes on Play, no song
        try journal.recordPlay(
            of: nil, for: sam, from: Self.start, seconds: 1_200, calendar: Self.utc)

        // Assert
        #expect(try journal.practiceDays(for: sam, in: Self.day, calendar: Self.utc).isEmpty)
        #expect(try journal.days(for: sam, in: Self.day, calendar: Self.utc).isEmpty)
    }

    @Test func playCountedAsPracticeMakesAPracticeDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(
                of: nil, for: sam, from: Self.start, seconds: 720, calendar: Self.utc))

        // Act
        try journal.countAsPractice(play)

        // Assert: a full day (ten minutes or more) from the counted play alone
        let days = try journal.days(for: sam, in: Self.day, calendar: Self.utc)
        #expect(try journal.practiceDays(for: sam, in: Self.day, calendar: Self.utc).count == 1)
        #expect(days.count == 1)
        #expect(days.first?.practicedSeconds == 720)
        #expect(days.first?.kind == .full)
    }

    @Test func onlyCountedPlaysAddToTheSecondsPlayedEachDay() throws {
        // Arrange: two days of play, one play not counted
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let calendar = Self.utc
        let nextDay = Self.start + 86_400
        for (from, seconds) in [(Self.start, 720.0), (Self.start + 1_000, 300), (nextDay, 120)] {
            let play = try #require(
                try journal.recordPlay(
                    of: nil, for: sam, from: from, seconds: seconds, calendar: calendar))
            if seconds != 300 { try journal.countAsPractice(play) }
        }
        let twoDays = DateInterval(start: Self.start, duration: 2 * 86_400)

        // Act
        let played = try journal.countedPlaySeconds(for: sam, in: twoDays, calendar: calendar)

        // Assert
        #expect(
            played == [
                DayNumber(Self.start, in: calendar): 720, DayNumber(nextDay, in: calendar): 120,
            ])
    }

    @Test func aCountedPlayAddsToTheSessionsThatDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 5)], at: Self.start, calendar: Self.utc)
        try journal.finish(session, at: Self.start + 300, pausedSeconds: 0)
        let play = try #require(
            try journal.recordPlay(
                of: nil, for: sam, from: Self.start + 600, seconds: 240, calendar: Self.utc))

        // Act
        try journal.countAsPractice(play)

        // Assert
        #expect(
            try journal.days(for: sam, in: Self.day, calendar: Self.utc).first?.practicedSeconds
                == 540)
    }

    @Test func aCountedPlayOfASongIsItsPracticeNotItsPlaying() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 180))
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 600, seconds: 60)

        // Act
        try journal.countAsPractice(play)

        // Assert
        let time = try await journal.time(on: songA, for: sam)
        #expect(time.practiceSeconds == 180)
        #expect(time.playingSeconds == 60)
    }

    @Test(
        arguments: [
            ([songA, songB, songC], songA), ([songB, songC], songC), ([songB], songB), ([], nil),
        ] as [([SongID], SongID?)])
    func theSongSpentTimeWithLastIsTheLatestOfThoseAsked(among: [SongID], last: SongID?) throws {
        // Arrange: a session on Song A, then Song B played, then Song A
        // played again, and free play and a session with no song last
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 5)], at: Self.start)
        try journal.finish(session, at: Self.start + 300, pausedSeconds: 0)
        try journal.recordPlay(of: songB, for: sam, from: Self.start + 600, seconds: 120)
        try journal.recordPlay(of: songC, for: sam, from: Self.start + 700, seconds: 60)
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 900, seconds: 60)
        try journal.recordPlay(of: nil, for: sam, from: Self.start + 1_200, seconds: 600)
        let scales = try journal.startSession(
            for: sam, song: nil, steps: [(.warmUp, 5)], at: Self.start + 1_900)
        try journal.finish(scales, at: Self.start + 2_200, pausedSeconds: 0)

        // Act
        let song = try journal.songPracticedLast(for: sam, among: Set(among))

        // Assert
        #expect(song == last)
    }

    @Test func theSongSpentTimeWithLastIsFoundPastManyOthers() throws {
        // Arrange: Song B played, then fifty sessions and plays of Song A
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.recordPlay(of: songB, for: sam, from: Self.start, seconds: 60)
        for minute in 1...50 {
            let at = Self.start + Double(minute) * 600
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 5)], at: at)
            try journal.finish(session, at: at + 120, pausedSeconds: 0)
            try journal.recordPlay(of: songA, for: sam, from: at + 300, seconds: 60)
        }

        // Act
        let song = try journal.songPracticedLast(for: sam, among: [songB, songC])

        // Assert
        #expect(song == songB)
    }

    @Test func theSongsLastSpentTimeWithAreThePersonsOwn() throws {
        // Arrange: Alex's song, and a session of Sam's not finished
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.recordPlay(of: songA, for: alex, from: Self.start, seconds: 60)
        _ = try journal.startSession(
            for: sam, song: songB, steps: [(.song, 5)], at: Self.start)

        // Act
        let song = try journal.songPracticedLast(for: sam, among: [songA, songB, songC])

        // Assert
        #expect(song == nil)
    }

    @Test func playUnderASecondIsNotRecorded() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let play = try journal.recordPlay(of: nil, for: sam, from: Self.start, seconds: 0.5)

        // Assert
        #expect(play == nil)
    }
}
