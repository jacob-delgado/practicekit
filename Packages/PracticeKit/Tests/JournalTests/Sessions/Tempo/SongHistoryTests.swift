import Foundation
import Journal
import PracticeVocabulary
import Testing

private let songA = SongID()
private let songB = SongID()

/// A song's history before a session, read from its own sessions as the
/// session starts: the earlier days a passing step's tempo ladder steps
/// from, as the person's whole history would give them.
@MainActor
struct SongHistoryTests {
    /// Friday, December 4, 2026, 00:00 UTC, which these tests call Monday.
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day: TimeInterval = 86_400
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// A finished session of `person` on `song` begun `hours` into day
    /// `days`: clean runs over `covering` at each of `tempos`, two of each.
    private static func practice(
        _ song: SongID, by person: Person, day days: Int, hours: Double = 18,
        covering: RepCoverage = .wholeSong, at tempos: [Int], in journal: Journal
    ) throws {
        try practice(
            song, by: person, beginning: monday + Double(days) * day + hours * 3_600,
            covering: covering, at: tempos, in: journal)
    }

    /// A finished session of `person` on `song` begun at `start`, on the
    /// day `calendar` names: clean runs over `covering` at each of
    /// `tempos`, two of each.
    @discardableResult
    private static func practice(
        _ song: SongID, by person: Person, beginning start: Date,
        covering: RepCoverage = .wholeSong, at tempos: [Int],
        calendar: Calendar = SongHistoryTests.calendar, in journal: Journal
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for (minute, bpm) in tempos.flatMap({ [$0, $0] }).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), covering: covering,
                in: step, at: start + Double(minute + 1) * 60)
        }
        try journal.finish(session, at: start + 1_800, pausedSeconds: 0)
        return session
    }

    @Test func aLinesEarlierDaysAreTheWholeHistorysBeforeTheSessionsDay() throws {
        // Arrange: Sam's Song A held whole on days 1 and 3, its verse on
        // day 2, and faster in a sitting earlier on day 5; his Song B and
        // Alex's Song A held faster on day 2
        let journal = try Journal.inMemory(knowing: songA, songB)
        let verse = try journal.section("Verse", of: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.practice(songA, by: sam, day: 1, at: [80], in: journal)
        try Self.practice(
            songA, by: sam, day: 2, covering: .section(id: verse, name: "Verse"), at: [85],
            in: journal)
        try Self.practice(songA, by: sam, day: 3, at: [90], in: journal)
        try Self.practice(songB, by: sam, day: 2, at: [120], in: journal)
        try Self.practice(songA, by: alex, day: 2, at: [120], in: journal)
        try Self.practice(songA, by: sam, day: 5, hours: 8, at: [99], in: journal)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday + 5 * Self.day + 18 * 3_600, calendar: Self.calendar)
        let sessionDay = Self.monday + 5 * Self.day
        let whole = try journal.heldTempoLines(
            for: sam, in: DateInterval(start: .distantPast, end: sessionDay), inARow: 2,
            calendar: Self.calendar)

        // Act
        let history = try journal.songHistory(
            of: songA, for: sam, before: session.startedAt, inARow: 2, calendar: Self.calendar)

        // Assert: the whole song's line and the verse's, as the whole
        // history gives them, and not the sitting earlier today
        for line in [
            TempoLine(song: songA, sectionID: nil), TempoLine(song: songA, sectionID: verse),
        ] {
            #expect(
                history.lines.days(of: line, before: session, in: Self.calendar)
                    == whole.days(of: line))
        }
        #expect(
            history.lines.days(of: TempoLine(song: songA, sectionID: nil)).map(\.bpm) == [
                80, 90, 99,
            ])
        #expect(
            history.lines.days(
                of: TempoLine(song: songA, sectionID: nil), before: session, in: Self.calendar
            ).map(\.bpm) == [80, 90])
    }

    /// Sam lives in New York, and practiced in Los Angeles on Monday,
    /// December 7: at 8 PM there, then from 11:40 PM there, 2:40 AM
    /// Tuesday in New York.
    @Test func aSessionPastMidnightStepsFromTheDaysBeforeItsOwn() throws {
        // Arrange: Song A held at 70 at 6 PM Sunday in New York, at 80 at
        // 8 PM Monday in Los Angeles, and at 90 in the session begun there
        // at 11:40 PM
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let (newYork, losAngeles) = (
            Self.calendar("America/New_York"), Self.calendar("America/Los_Angeles")
        )
        let sunday6PM = Date(timeIntervalSince1970: 1_796_598_000)
        try Self.practice(
            songA, by: sam, beginning: sunday6PM, at: [70], calendar: newYork, in: journal)
        try Self.practice(
            songA, by: sam, beginning: Date(timeIntervalSince1970: 1_796_702_400), at: [80],
            calendar: losAngeles, in: journal)
        let late = try Self.practice(
            songA, by: sam, beginning: Date(timeIntervalSince1970: 1_796_715_600), at: [90],
            calendar: losAngeles, in: journal)
        let history = try journal.songHistory(
            of: songA, for: sam, before: late.startedAt, inARow: 2, calendar: newYork)

        // Act
        let days = history.lines.days(
            of: TempoLine(song: songA, sectionID: nil), before: late, in: newYork)

        // Assert: Sunday's alone, Monday being the late session's own day
        #expect(days.map(\.bpm) == [70])
        #expect(days.map(\.day) == [newYork.startOfDay(for: sunday6PM)])
    }
}
