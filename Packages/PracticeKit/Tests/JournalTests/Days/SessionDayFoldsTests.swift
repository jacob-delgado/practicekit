import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song these tests practice.
private let song = SongID()

/// A session's tempo lines, cold runs, part misses and recent days, each
/// on the day the session began, in the time zone it began in: a run
/// past midnight counts on the session's day, and a traveler's session
/// on its own day wherever it is read.
@MainActor
struct SessionDayFoldsTests {
    private static let newYork = calendar("America/New_York")
    private static let tokyo = calendar("Asia/Tokyo")
    private static let losAngeles = calendar("America/Los_Angeles")
    /// The song's chorus, from 0:30 to 0:50.
    private static let chorus = SongSection(name: "Chorus", start: 30, end: 50)

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// `hour`:`minute` on `month` `day`, 2026, in `calendar`.
    private static func moment(
        _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0, in calendar: Calendar
    ) throws -> Date {
        try #require(
            calendar.date(
                from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute)
            ))
    }

    /// The week of Monday, December 7, 2026, as New York reads it.
    private static func weekInNewYork() throws -> DateInterval {
        DateInterval(
            start: try moment(12, 7, 0, in: newYork), end: try moment(12, 14, 0, in: newYork))
    }

    /// A rep `seconds` into its session: clean or not at `bpm`, the cold
    /// run or not, over the whole song unless `over` says.
    private struct Rep {
        let seconds: Double
        let bpm: Int
        var isClean = true
        var isColdRun = false
        var over: RepCoverage = .wholeSong
    }

    /// Five clean reps at `bpm`, a minute apart from `minute` on.
    private static func held(at bpm: Int, from minute: Int = 1) -> [Rep] {
        (minute..<minute + 5).map { Rep(seconds: Double($0) * 60, bpm: bpm) }
    }

    /// `person`'s finished session on the song, begun at `start` in
    /// `calendar`'s time zone, its song step's `reps`.
    @discardableResult
    private static func practice(
        _ reps: [Rep], at start: Date, in calendar: Calendar, by person: Person,
        in journal: Journal
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 30)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for rep in reps {
            try journal.recordRep(
                clean: rep.isClean, coldRun: rep.isColdRun, tempo: .song(atBPM: rep.bpm),
                covering: rep.over, in: step, at: start + rep.seconds)
        }
        try journal.finish(
            session, at: start + (reps.map(\.seconds).max() ?? 0) + 60, pausedSeconds: 0)
        return session
    }

    @Test func aColdRunPastMidnightIsOnTheDayItsSessionBegan() throws {
        // Arrange: a session begun at 23:40 on Monday in New York, its
        // cold run at 00:05
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            [Rep(seconds: 25 * 60, bpm: 80, isColdRun: true)],
            at: try Self.moment(12, 7, 23, 40, in: Self.newYork), in: Self.newYork, by: sam,
            in: journal)

        // Act
        let coldRuns = try journal.coldRuns(
            for: sam, in: try Self.weekInNewYork(), calendar: Self.newYork)

        // Assert: Monday's
        #expect(
            coldRuns[song] == [
                ColdRunPoint(
                    day: try Self.moment(12, 7, 0, in: Self.newYork), bpm: 80, isClean: true,
                    guitar: .heard)
            ])
    }

    @Test func aRunHeldPastMidnightHoldsOnTheDayItsSessionBegan() throws {
        // Arrange: a session begun at 23:50 on Monday in New York, five
        // clean at 80 before midnight and five at 90 after it
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            Self.held(at: 80) + Self.held(at: 90, from: 11),
            at: try Self.moment(12, 7, 23, 50, in: Self.newYork), in: Self.newYork, by: sam,
            in: journal)

        // Act
        let lines = try journal.heldTempoLines(
            for: sam, in: try Self.weekInNewYork(), inARow: 5, calendar: Self.newYork)

        // Assert: one day, Monday, at the best it held, and its fastest run
        let monday = try Self.moment(12, 7, 0, in: Self.newYork)
        #expect(lines.songs[song] == [DayTempo(day: monday, bpm: 90)])
        #expect(
            lines.fastest[TempoLine(song: song, sectionID: nil)] == [
                DayTempo(day: monday, bpm: 90)
            ])
    }

    @Test func aRunHeldPastMidnightGetsBetterOnTheDayItsSessionBegan() throws {
        // Arrange: a session begun at 23:50 on Monday in New York, five
        // clean at 80 before midnight and five at 90 after it
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.practice(
            Self.held(at: 80) + Self.held(at: 90, from: 11),
            at: try Self.moment(12, 7, 23, 50, in: Self.newYork), in: Self.newYork, by: sam,
            in: journal)
        let reps = try #require(session.orderedSteps.first).orderedReps

        // Act
        let held = Journal.heldTempoEachDay(of: reps, inARow: 5)

        // Assert: Monday's best
        #expect(
            held == [DayNumber(try Self.moment(12, 7, 0, in: Self.newYork), in: Self.newYork): 90])
    }

    @Test func theRecentDaysAreNinetyWholeDaysOfSessionsOnTheirOwnDays() throws {
        // Arrange: on Wednesday, December 9, in New York, the 90 days
        // begin on September 11. Held at 80 in Tokyo at 08:00 on September
        // 11, 19:00 the day before in New York; at 90 in Los Angeles at
        // 22:00 on September 10, 01:00 on the 11th in New York
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            Self.held(at: 80), at: try Self.moment(9, 11, 8, in: Self.tokyo), in: Self.tokyo,
            by: sam, in: journal)
        try Self.practice(
            Self.held(at: 90), at: try Self.moment(9, 10, 22, in: Self.losAngeles),
            in: Self.losAngeles, by: sam, in: journal)
        let now = try Self.moment(12, 9, 18, in: Self.newYork)

        // Act
        let recent = try #require(
            PracticeMethod.recentWindow(endingOn: DayNumber(now, in: Self.newYork)))
        let practice = try journal.recentPractice(
            ofSong: song, for: sam, from: recent.lowerBound, calendar: Self.newYork)
        let held = try journal.heldTempo(
            ofSong: song, for: sam, from: recent.lowerBound, calendar: Self.newYork)

        // Assert: Tokyo's, on September 11, the first of the 90; not Los
        // Angeles's, the day before them
        let first = try Self.moment(9, 11, 0, in: Self.newYork)
        #expect(recent.lowerBound == DayNumber(first, in: Self.newYork))
        #expect(practice.days.songs.count == 1)
        #expect(practice.lines.songs[song] == [DayTempo(day: first, bpm: 80)])
        #expect(held == DayTempo(day: first, bpm: 80))
    }

    @Test func aPartsMissesTodayAreOfTodaysSessionsWhereverTheyBegan() throws {
        // Arrange: Tuesday, December 8, in New York. A miss over the
        // chorus in Tokyo at 08:00 on Tuesday, 18:00 Monday in New York;
        // two in Los Angeles at 22:00 on Monday, 01:00 Tuesday in New York
        let journal = try Journal.inMemory(knowing: song)
        try journal.setSections(SongSections([Self.chorus]), of: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let missed = Rep(
            seconds: 60, bpm: 80, isClean: false,
            over: .section(id: Self.chorus.id, name: Self.chorus.name))
        try Self.practice(
            [missed], at: try Self.moment(12, 8, 8, in: Self.tokyo), in: Self.tokyo, by: sam,
            in: journal)
        try Self.practice(
            [missed, Rep(seconds: 120, bpm: 80, isClean: false, over: missed.over)],
            at: try Self.moment(12, 7, 22, in: Self.losAngeles), in: Self.losAngeles, by: sam,
            in: journal)
        let parts = PartsOfSong(
            song: song, sections: [.init(id: Self.chorus.id, seconds: 30...50)], cleanToPass: 5)

        // Act
        let misses = try journal.missesByPart(
            parts, for: sam, onDayOf: try Self.moment(12, 8, 12, in: Self.newYork),
            calendar: Self.newYork)

        // Assert: Tokyo's, begun on Tuesday where it began
        #expect(misses == [Self.chorus.id: 1])
    }
}
