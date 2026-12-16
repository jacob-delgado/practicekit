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
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day = DateInterval(start: start - 3_600, duration: 86_400)

    @Test func freePlayIsPlayingNotAPracticeDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: twenty minutes on Play, no song
        try journal.recordPlay(of: nil, for: sam, from: Self.start, seconds: 1_200)

        // Assert
        #expect(try journal.practiceDays(for: sam, in: Self.day).isEmpty)
        #expect(try journal.days(for: sam, in: Self.day).isEmpty)
    }

    @Test func playCountedAsPracticeMakesAPracticeDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(of: nil, for: sam, from: Self.start, seconds: 720))

        // Act
        try journal.countAsPractice(play)

        // Assert: a full day (ten minutes or more) from the counted play alone
        let days = try journal.days(for: sam, in: Self.day)
        #expect(try journal.practiceDays(for: sam, in: Self.day).count == 1)
        #expect(days.count == 1)
        #expect(days.first?.practicedSeconds == 720)
        #expect(days.first?.kind == .full)
    }

    @Test func onlyCountedPlaysAddToTheSecondsPlayedEachDay() throws {
        // Arrange: two days of play, one play not counted
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let nextDay = Self.start + 86_400
        for (from, seconds) in [(Self.start, 720.0), (Self.start + 1_000, 300), (nextDay, 120)] {
            let play = try #require(
                try journal.recordPlay(of: nil, for: sam, from: from, seconds: seconds))
            if seconds != 300 { try journal.countAsPractice(play) }
        }
        let twoDays = DateInterval(start: Self.start, duration: 2 * 86_400)

        // Act
        let played = try journal.countedPlaySeconds(for: sam, in: twoDays, calendar: calendar)

        // Assert
        #expect(played == [Self.start: 720, nextDay: 120])
    }

    @Test func aCountedPlayAddsToTheSessionsThatDay() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 5)], at: Self.start)
        try journal.finish(session, at: Self.start + 300, pausedSeconds: 0)
        let play = try #require(
            try journal.recordPlay(of: nil, for: sam, from: Self.start + 600, seconds: 240))

        // Act
        try journal.countAsPractice(play)

        // Assert
        #expect(try journal.days(for: sam, in: Self.day).first?.practicedSeconds == 540)
    }

    @Test func aCountedPlayOfASongIsItsPracticeNotItsPlaying() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 180))
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 600, seconds: 60)

        // Act
        try journal.countAsPractice(play)

        // Assert
        let time = try journal.time(on: songA, for: sam)
        #expect(time.practiceSeconds == 180)
        #expect(time.playingSeconds == 60)
    }

    @Test func theSongsLastSpentTimeWithComeLatestFirst() throws {
        // Arrange: a session on Song A, then Song B played, then Song A
        // played again, and free play with no song last
        let journal = try Journal.inMemory(knowing: songA, songB, songC)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 5)], at: Self.start)
        try journal.finish(session, at: Self.start + 300, pausedSeconds: 0)
        try journal.recordPlay(of: songB, for: sam, from: Self.start + 600, seconds: 120)
        try journal.recordPlay(of: songC, for: sam, from: Self.start + 700, seconds: 60)
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 900, seconds: 60)
        try journal.recordPlay(of: nil, for: sam, from: Self.start + 1_200, seconds: 600)

        // Act
        let songs = try journal.songsByLastTime(for: sam)

        // Assert: each once, at its latest
        #expect(songs == [songA, songC, songB])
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
        let songs = try journal.songsByLastTime(for: sam)

        // Assert
        #expect(songs.isEmpty)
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
