import Foundation
import Journal
import PracticeVocabulary
import Testing

private let songA = SongID()
private let songB = SongID()

/// The tempo a song was last held at in the last 90 days, read from its
/// sessions newest first: where Today's play-through of it starts, as the
/// person's tempo lines over those days would say.
@MainActor
struct HeldTempoOfSongTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    private static let day: TimeInterval = 86_400
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    /// A finished session of `person` on `song` begun `hours` into day
    /// `days`, its song step's clean runs at `tempos` a minute apart.
    private static func practice(
        _ song: SongID, by person: Person, day days: Int, hours: Double = 18, at tempos: [Int?],
        in journal: Journal
    ) throws {
        let start = monday + Double(days) * day + hours * 3_600
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start)
        let step = try #require(session.orderedSteps.first)
        for (minute, bpm) in tempos.enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), in: step,
                at: start + Double(minute + 1) * 60)
        }
        try journal.finish(session, at: start + 1_800, pausedSeconds: 0)
    }

    /// The day and tempo `person` held `song` at last before `date`, both ways:
    /// read newest first, and from the lines of the 90 days before it.
    private static func held(
        _ song: SongID, by person: Person, before date: Date, in journal: Journal
    ) throws -> (newestFirst: DayTempo?, wholeHistory: DayTempo?) {
        let start = try #require(
            calendar.date(byAdding: .day, value: -PracticeMethod.recentDays, to: date))
        let lines = try journal.heldTempoLines(
            for: person, in: DateInterval(start: start, end: date), inARow: 2,
            calendar: calendar)
        return (
            try journal.heldTempo(
                ofSong: song, for: person, before: date, inARow: 2, calendar: calendar),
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
        let held = try Self.held(songA, by: sam, before: Self.monday + 6 * Self.day, in: journal)

        // Assert
        #expect(held.newestFirst?.bpm == 90)
        #expect(held.newestFirst == held.wholeHistory)
    }

    @Test func aTempoHeldLongAgoIsFoundPastSessionsHoldingNone() throws {
        // Arrange: Song A held at 80 on day 0, then twenty sessions on it
        // holding nothing
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 0, at: [80, 80], in: journal)
        for day in 1...20 {
            try Self.practice(songA, by: sam, day: day, at: [90, nil], in: journal)
        }

        // Act
        let held = try Self.held(songA, by: sam, before: Self.monday + 30 * Self.day, in: journal)

        // Assert
        #expect(held.newestFirst?.bpm == 80)
        #expect(held.newestFirst == held.wholeHistory)
    }

    @Test func aDayHeldInManySessionsIsItsFastestWhicheverCameFirst() throws {
        // Arrange: on day 2, Song A held at 95 in its first sitting, then
        // at 90 in ten more; the evening before's sitting ran past
        // midnight and held 99 on day 2 too
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 1, hours: 23.95, at: [99, 99, 99, 99], in: journal)
        try Self.practice(songA, by: sam, day: 2, hours: 8, at: [95, 95], in: journal)
        for sitting in 0..<10 {
            try Self.practice(
                songA, by: sam, day: 2, hours: 9 + Double(sitting), at: [90, 90], in: journal)
        }

        // Act
        let held = try Self.held(songA, by: sam, before: Self.monday + 3 * Self.day, in: journal)

        // Assert
        #expect(held.newestFirst?.bpm == 99)
        #expect(held.newestFirst == held.wholeHistory)
    }

    @Test func aSongNeverHeldHasNone() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80], in: journal)
        try Self.practice(songA, by: sam, day: 5, at: [90, 90], in: journal)

        // Act
        let held = try Self.held(songA, by: sam, before: Self.monday + 4 * Self.day, in: journal)

        // Assert
        #expect(held.newestFirst == nil)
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
            songA, by: sam, before: Self.monday + 96 * Self.day, in: journal)
        let past = try Self.held(
            songA, by: sam, before: Self.monday + 101 * Self.day, in: journal)

        // Assert
        #expect(within.newestFirst?.bpm == 85)
        #expect(past.newestFirst == nil)
        #expect(past.newestFirst == past.wholeHistory)
    }

    @Test func sessionsBegunTogetherAreEachReadOnce() throws {
        // Arrange: six sittings on Song A begun at one moment, more than a
        // page, held at 80 to 85
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for bpm in 80...85 {
            try Self.practice(songA, by: sam, day: 1, at: [bpm, bpm], in: journal)
        }

        // Act
        let held = try Self.held(songA, by: sam, before: Self.monday + 3 * Self.day, in: journal)

        // Assert
        #expect(held.newestFirst?.bpm == 85)
        #expect(held.newestFirst == held.wholeHistory)
    }
}
