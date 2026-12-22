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
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    private static let day: TimeInterval = 86_400
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    /// A finished session of `person` on `song` begun `hours` into day
    /// `days`: clean runs over `covering` at each of `tempos`, two of each.
    private static func practice(
        _ song: SongID, by person: Person, day days: Int, hours: Double = 18,
        covering: RepCoverage = .wholeSong, at tempos: [Int], in journal: Journal
    ) throws {
        let start = monday + Double(days) * day + hours * 3_600
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        for (minute, bpm) in tempos.flatMap({ [$0, $0] }).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), covering: covering,
                in: step, at: start + Double(minute + 1) * 60)
        }
        try journal.finish(session, at: start + 1_800, pausedSeconds: 0)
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
        let sessionStart = Self.monday + 5 * Self.day + 18 * 3_600
        let sessionDay = Self.monday + 5 * Self.day
        let whole = try journal.heldTempoLines(
            for: sam, in: DateInterval(start: .distantPast, end: sessionDay), inARow: 2,
            calendar: Self.calendar)

        // Act
        let history = try journal.songHistory(
            of: songA, for: sam, before: sessionStart, inARow: 2, calendar: Self.calendar)

        // Assert: the whole song's line and the verse's, as the whole
        // history gives them, and not the sitting earlier today
        for line in [
            TempoLine(song: songA, sectionID: nil), TempoLine(song: songA, sectionID: verse),
        ] {
            #expect(history.lines.days(of: line, before: sessionDay) == whole.days(of: line))
        }
        #expect(
            history.lines.days(of: TempoLine(song: songA, sectionID: nil)).map(\.bpm) == [
                80, 90, 99,
            ])
        #expect(
            history.lines.days(of: TempoLine(song: songA, sectionID: nil), before: sessionDay).map(
                \.bpm) == [80, 90])
    }
}
