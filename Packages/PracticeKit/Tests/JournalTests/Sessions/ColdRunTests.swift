import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// A song's cold run is the day's first play of it: a later sitting the
/// same day plays it warm from the earlier one.
@MainActor
struct ColdRunTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let hour: TimeInterval = 3_600

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A session on `song` at `date` whose first rep is its cold run.
    private static func coldRun(
        of song: SongID, by person: Person, in journal: Journal, at date: Date
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 30)], at: date)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 80), in: step, at: date + 60)
    }

    @Test func aLaterSittingTheSameDayFindsTheColdRunPlayed() throws {
        // Arrange: Song A's cold run at 9:00
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.coldRun(of: songA, by: sam, in: journal, at: Self.monday + 9 * Self.hour)

        // Act
        let played = try journal.hasPlayedColdRun(
            ofSong: songA, for: sam, onDayOf: Self.monday + 11 * Self.hour,
            calendar: Self.calendar)

        // Assert
        #expect(played)
    }

    @Test func anotherDayOrSongOrPersonHasItsOwnColdRun() throws {
        // Arrange: Sam's cold run of Song A on Monday at 9:00
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.coldRun(of: songA, by: sam, in: journal, at: Self.monday + 9 * Self.hour)
        let later = Self.monday + 11 * Self.hour

        // Act
        let tuesday = try journal.hasPlayedColdRun(
            ofSong: songA, for: sam, onDayOf: later + 24 * Self.hour, calendar: Self.calendar)
        let otherSong = try journal.hasPlayedColdRun(
            ofSong: songB, for: sam, onDayOf: later, calendar: Self.calendar)
        let otherPerson = try journal.hasPlayedColdRun(
            ofSong: songA, for: alex, onDayOf: later, calendar: Self.calendar)

        // Assert
        #expect(!tuesday)
        #expect(!otherSong)
        #expect(!otherPerson)
    }

    @Test func aColdRunLaterThatDayIsntPlayedYetEarlierInIt() throws {
        // Arrange: Song A's cold run at 18:00
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.coldRun(of: songA, by: sam, in: journal, at: Self.monday + 18 * Self.hour)

        // Act
        let played = try journal.hasPlayedColdRun(
            ofSong: songA, for: sam, onDayOf: Self.monday + 11 * Self.hour,
            calendar: Self.calendar)

        // Assert
        #expect(!played)
    }

    @Test func aSessionWithNoColdRunLeavesItToTheNext() throws {
        // Arrange: a morning session on Song A with only a warm rep
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 30)],
            at: Self.monday + 9 * Self.hour)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: step,
            at: Self.monday + 9 * Self.hour)

        // Act
        let played = try journal.hasPlayedColdRun(
            ofSong: songA, for: sam, onDayOf: Self.monday + 11 * Self.hour,
            calendar: Self.calendar)

        // Assert
        #expect(!played)
    }

    @Test func aColdRunPlayedPastMidnightInASessionBegunTheEveningBeforeCounts() throws {
        // Arrange: a session begun Sunday at 23:30 whose cold run is played
        // Monday at 00:10
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 30)], at: Self.monday - Self.hour / 2)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 80), in: step,
            at: Self.monday + Self.hour / 6)

        // Act
        let played = try journal.hasPlayedColdRun(
            ofSong: songA, for: sam, onDayOf: Self.monday + 9 * Self.hour,
            calendar: Self.calendar)

        // Assert
        #expect(played)
    }
}
