import Foundation
import Journal
import PracticeVocabulary
import Testing

private let songA = SongID()
private let songB = SongID()

/// The tempo a song was last held at in the last 90 days, read from its
/// day summaries: where Today's play-through of it starts, as the
/// person's tempo lines over those days would say.
@MainActor
struct HeldTempoOfSongTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day: TimeInterval = 86_400
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    /// A finished session of `person` on `song` begun `hours` into day
    /// `days`, its song step's clean runs a minute apart, three at each of
    /// `tempos`: two tempos alike in a row hold it, six clean runs being
    /// more than the five that hold a tempo, and one alone doesn't.
    private static func practice(
        _ song: SongID, by person: Person, day days: Int, hours: Double = 18, at tempos: [Int?],
        in journal: Journal
    ) throws {
        let start = monday + Double(days) * day + hours * 3_600
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for (minute, bpm) in tempos.flatMap({ Array(repeating: $0, count: 3) }).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), in: step,
                at: start + Double(minute + 1) * 60)
        }
        try journal.finish(session, at: start + 1_800, pausedSeconds: 0)
    }

    /// The day and tempo `person` held `song` at last in the 90 days
    /// ending with `date`'s, both ways: read from the day summaries, and
    /// from the lines of those days.
    private static func held(
        _ song: SongID, by person: Person, asOf date: Date, in journal: Journal
    ) throws -> (summaries: DayTempo?, wholeHistory: DayTempo?) {
        let recent = try #require(
            PracticeMethod.recentWindow(endingOn: DayNumber(date, in: calendar)))
        let lines = try journal.heldTempoLines(
            for: person,
            in: DateInterval(
                start: recent.lowerBound.start(in: calendar),
                end: recent.upperBound.start(in: calendar) + day),
            inARow: PracticeMethod.cleanInARow, calendar: calendar)
        return (
            try journal.heldTempo(
                ofSong: song, for: person, from: recent.lowerBound, calendar: calendar),
            lines.songs[song]?.last
        )
    }

    @Test func theTempoIsTheLatestDayHeldOfTheWholeSong() throws {
        // Arrange: Song A held at 80 on day 1, at 90 on day 3, then played
        // once at 100 on day 4; Song B and Alex's Song A held faster
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80, 80], in: journal)
        try Self.practice(songA, by: sam, day: 3, at: [90, 90], in: journal)
        try Self.practice(songA, by: sam, day: 4, at: [100], in: journal)
        try Self.practice(songB, by: sam, day: 4, at: [120, 120], in: journal)
        try Self.practice(songA, by: alex, day: 4, at: [120, 120], in: journal)

        // Act
        let held = try Self.held(songA, by: sam, asOf: Self.monday + 6 * Self.day, in: journal)

        // Assert
        #expect(held.summaries?.bpm == 90)
        #expect(held.summaries == held.wholeHistory)
    }

    @Test func aTempoHeldLongAgoIsFoundPastDaysHoldingNone() throws {
        // Arrange: Song A held at 80 on day 0, then twenty sessions on it
        // holding nothing
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 0, at: [80, 80], in: journal)
        for day in 1...20 {
            try Self.practice(songA, by: sam, day: day, at: [90, nil], in: journal)
        }

        // Act
        let held = try Self.held(songA, by: sam, asOf: Self.monday + 30 * Self.day, in: journal)

        // Assert
        #expect(held.summaries?.bpm == 80)
        #expect(held.summaries == held.wholeHistory)
    }

    @Test func aDayHeldInManySessionsIsItsFastestWhicheverCameFirst() throws {
        // Arrange: on day 2, Song A held at 95 in its first sitting, then
        // at 90 in ten more; the evening before's sitting ran past
        // midnight and held 99, on day 1, the day it began
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 1, hours: 23.95, at: [99, 99, 99, 99], in: journal)
        try Self.practice(songA, by: sam, day: 2, hours: 8, at: [95, 95], in: journal)
        for sitting in 0..<10 {
            try Self.practice(
                songA, by: sam, day: 2, hours: 9 + Double(sitting), at: [90, 90], in: journal)
        }

        // Act
        let held = try Self.held(songA, by: sam, asOf: Self.monday + 3 * Self.day, in: journal)

        // Assert: day 2's fastest
        #expect(held.summaries?.bpm == 95)
        #expect(held.summaries == held.wholeHistory)
    }

    @Test func aSongNeverHeldHasNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80], in: journal)
        try Self.practice(songB, by: sam, day: 2, at: [90, 90], in: journal)

        // Act
        let held = try Self.held(songA, by: sam, asOf: Self.monday + 4 * Self.day, in: journal)

        // Assert
        #expect(held.summaries == nil)
        #expect(held.wholeHistory == nil)
    }

    @Test func aTempoHeldMoreThanNinetyDaysAgoIsNotWhereItWasLeftOff() throws {
        // Arrange: Song A held at 80 on day 0 and at 85 on day 10, then
        // played at 90 without holding it on day 95
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 0, at: [80, 80], in: journal)
        try Self.practice(songA, by: sam, day: 10, at: [85, 85], in: journal)
        try Self.practice(songA, by: sam, day: 95, at: [90], in: journal)

        // Act
        let within = try Self.held(
            songA, by: sam, asOf: Self.monday + 96 * Self.day, in: journal)
        let past = try Self.held(
            songA, by: sam, asOf: Self.monday + 101 * Self.day, in: journal)

        // Assert
        #expect(within.summaries?.bpm == 85)
        #expect(past.summaries == nil)
        #expect(past.summaries == past.wholeHistory)
    }

    @Test func sessionsBegunTogetherAreEachReadOnce() throws {
        // Arrange: six sittings on Song A begun at one moment, held at 80
        // to 85
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for bpm in 80...85 {
            try Self.practice(songA, by: sam, day: 1, at: [bpm, bpm], in: journal)
        }

        // Act
        let held = try Self.held(songA, by: sam, asOf: Self.monday + 3 * Self.day, in: journal)

        // Assert
        #expect(held.summaries?.bpm == 85)
        #expect(held.summaries == held.wholeHistory)
    }
}
