import Foundation
import Journal
import Testing

@MainActor
struct PlayTimeTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day = DateInterval(start: start - 3_600, duration: 86_400)

    @Test func freePlayIsPlayingNotAPracticeDay() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: twenty minutes on Play, no song
        try journal.recordPlay(of: "", for: sam, from: Self.start, seconds: 1_200)

        // Assert
        #expect(try journal.practiceDays(for: sam, in: Self.day).isEmpty)
        #expect(try journal.days(for: sam, in: Self.day).isEmpty)
    }

    @Test func playCountedAsPracticeMakesAPracticeDay() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(of: "", for: sam, from: Self.start, seconds: 720))

        // Act
        try journal.countAsPractice(play)

        // Assert: a full day (ten minutes or more) from the counted play alone
        let days = try journal.days(for: sam, in: Self.day)
        #expect(try journal.practiceDays(for: sam, in: Self.day).count == 1)
        #expect(days.count == 1)
        #expect(days.first?.practicedSeconds == 720)
        #expect(days.first?.kind == .full)
    }

    @Test func aCountedPlayAddsToTheSessionsThatDay() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 5, songPath: "Song A", steps: [("song", 5)], at: Self.start)
        try journal.finish(session, at: Self.start + 300, pausedSeconds: 0)
        let play = try #require(
            try journal.recordPlay(of: "", for: sam, from: Self.start + 600, seconds: 240))

        // Act
        try journal.countAsPractice(play)

        // Assert
        #expect(try journal.days(for: sam, in: Self.day).first?.practicedSeconds == 540)
    }

    @Test func aCountedPlayOfASongIsItsPracticeNotItsPlaying() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let play = try #require(
            try journal.recordPlay(of: "Song A", for: sam, from: Self.start, seconds: 180))
        try journal.recordPlay(of: "Song A", for: sam, from: Self.start + 600, seconds: 60)

        // Act
        try journal.countAsPractice(play)

        // Assert
        let time = try journal.time(on: "Song A", for: sam)
        #expect(time.practiceSeconds == 180)
        #expect(time.playingSeconds == 60)
    }

    @Test func playUnderASecondIsNotRecorded() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let play = try journal.recordPlay(of: "", for: sam, from: Self.start, seconds: 0.5)

        // Assert
        #expect(play == nil)
    }
}
