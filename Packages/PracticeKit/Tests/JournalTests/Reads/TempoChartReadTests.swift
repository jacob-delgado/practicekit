import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song these tests practice.
private let song = SongID()
/// A song practiced beside it, now and then.
private let otherSong = SongID()
/// The song's chorus, as the journal keeps it at first.
private let chorus = SongSection(name: "Chorus", start: 30, end: 45)

/// Progress's tempo chart as read from the day summaries
/// (`Journal.tempoChartRead`): what the range's sessions say of its
/// lines and cold runs, what every day says of each song's full-speed
/// stage, and its sections named as their song names them now.
@MainActor
struct TempoChartReadTests {
    /// Friday, December 4, 2026, 00:00 UTC: the history's first day.
    private static let firstDay = Date(timeIntervalSince1970: 1_796_342_400)
    private static let coldRunDaysToPass = 3

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func day(_ number: Int) -> Date {
        firstDay + Double(number) * 86_400
    }

    /// How a day's cold run went, and what it was over.
    private struct ColdRun {
        let bpm: Int
        let isClean: Bool
        let alone: Bool
        var covering = RepCoverage.wholeSong
    }

    /// A finished session on `song` on day `number`: its cold run, if
    /// any, then five clean runs at `bpm` over `covering`, and one at
    /// `bpm + 4`.
    private static func practice(
        _ journal: Journal, _ person: Person, song: SongID = song, on number: Int, bpm: Int,
        coldRun: ColdRun? = nil, covering: RepCoverage = .wholeSong
    ) throws {
        let start = day(number) + 18 * 3_600
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        if let coldRun {
            try journal.recordRep(
                clean: coldRun.isClean, coldRun: true, tempo: .song(atBPM: coldRun.bpm),
                guitar: coldRun.alone ? .silent : .heard, covering: coldRun.covering, in: step,
                at: start + 1)
        }
        for (index, played) in ([bpm, bpm, bpm, bpm, bpm, bpm + 4]).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: played), covering: covering,
                in: step, at: start + Double(index + 2))
        }
        try journal.finish(session, at: start + 600, pausedSeconds: 0)
    }

    /// Forty days: the song a day in three, slower early and at full
    /// speed from day 12, its chorus on other days, a cold run on each of
    /// its days, alone from day 15, missed on day 27; the other song now
    /// and then.
    private static func fortyDays() throws -> (Journal, Person) {
        let journal = try Journal.uncheckedInMemory(knowing: song, otherSong)
        try journal.setSections(SongSections([chorus]), of: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for number in 0..<40 {
            switch number % 3 {
            case 0:
                let bpm = min(70 + 3 * number, Int(KnownSong.tempoBPM))
                let cold = ColdRun(bpm: bpm, isClean: number != 27, alone: number >= 15)
                try practice(journal, sam, on: number, bpm: bpm, coldRun: cold)
            case 1:
                try practice(
                    journal, sam, on: number, bpm: 60 + number,
                    covering: .section(id: chorus.id, name: chorus.name))
            default:
                if number % 5 == 0 {
                    try practice(journal, sam, song: otherSong, on: number, bpm: 90)
                }
            }
        }
        return (journal, sam)
    }

    @Test(arguments: [nil, 20, 38])
    func theRangesLinesAndColdRunsAreWhatItsSessionsSay(from first: Int?) async throws {
        // Arrange
        let (journal, sam) = try Self.fortyDays()
        let start = first.map(Self.day) ?? .distantPast
        let range = DateInterval(start: start, end: Self.day(40))

        // Act
        let read = try await journal.tempoChartRead(
            of: sam, from: start, canPlay: [song: Self.day(25)], asOf: Self.day(40),
            coldRunDaysToPass: Self.coldRunDaysToPass, calendar: Self.calendar)

        // Assert
        let held = try journal.heldTempoLines(
            for: sam, in: range, inARow: PracticeMethod.cleanInARow, calendar: Self.calendar)
        #expect(read.held == held)
        #expect(
            read.coldRuns == (try journal.coldRuns(for: sam, in: range, calendar: Self.calendar)))
        #expect(read.canPlay == [song: Self.day(25)])
        #expect(read.firstDay == Self.calendar.startOfDay(for: start))
    }

    @Test(arguments: [nil, 20, 38])
    func eachSongsStageIsWhatEveryDayOfItSays(from first: Int?) async throws {
        // Arrange
        let (journal, sam) = try Self.fortyDays()
        let ever = DateInterval(start: .distantPast, end: Self.day(40))

        // Act
        let read = try await journal.tempoChartRead(
            of: sam, from: first.map(Self.day) ?? .distantPast, canPlay: [:], asOf: Self.day(40),
            coldRunDaysToPass: Self.coldRunDaysToPass, calendar: Self.calendar)

        // Assert: each song with a whole line in the range, as every day
        // of it says
        let held = try journal.heldTempoLines(
            for: sam, in: ever, inARow: PracticeMethod.cleanInARow, calendar: Self.calendar)
        let coldRuns = try journal.coldRuns(for: sam, in: ever, calendar: Self.calendar)
        #expect(Set(read.stages.keys) == Set(read.held.songs.keys))
        for (song, stage) in read.stages {
            #expect(
                Self.stage(held: stage.held, coldRuns: stage.coldRuns)
                    == Self.stage(held: held.songs[song] ?? [], coldRuns: coldRuns[song] ?? []))
        }
        #expect(
            read.stages[song].map { Self.stage(held: $0.held, coldRuns: $0.coldRuns) } == .ready)
    }

    private static func stage(held: [DayTempo], coldRuns: [ColdRunPoint]) -> FullSpeedStage {
        FullSpeedStage(
            held: held, coldRuns: coldRuns, fullSpeedBPM: Int(KnownSong.tempoBPM),
            coldRunDaysNeeded: coldRunDaysToPass)
    }

    @Test func aDayWhoseColdRunWasOverAPartIsKeptApart() async throws {
        // Arrange: day 0, the whole song's cold run; day 1, the chorus's
        // alone; day 2, a plain loop's
        let journal = try Journal.inMemory(knowing: song)
        try journal.setSections(SongSections([chorus]), of: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let parts = [RepCoverage.wholeSong, .section(id: chorus.id, name: chorus.name), .loop]
        for (number, part) in parts.enumerated() {
            let cold = ColdRun(bpm: 80, isClean: true, alone: false, covering: part)
            try Self.practice(journal, sam, on: number, bpm: 80, coldRun: cold)
        }

        // Act
        let read = try await journal.tempoChartRead(
            of: sam, from: Self.firstDay, canPlay: [:], asOf: Self.day(3),
            coldRunDaysToPass: Self.coldRunDaysToPass, calendar: Self.calendar)

        // Assert
        #expect(read.coldRunsOverALoop[song] == [Self.day(1), Self.day(2)])
        #expect(read.coldRuns[song]?.map(\.day) == [Self.day(0)])
    }

    /// A section's name as the chart says it, once the chorus was renamed,
    /// or removed, after it was held.
    enum SectionChange: CaseIterable {
        case renamed, removed

        var name: String {
            switch self {
            case .renamed: "Refrain"
            case .removed: "Chorus"
            }
        }
    }

    @Test(arguments: SectionChange.allCases)
    func aSectionsLineIsNamedAsItsSongNamesItNow(_ change: SectionChange) async throws {
        // Arrange: the chorus held, then renamed or removed
        let journal = try Journal.inMemory(knowing: song)
        try journal.setSections(SongSections([chorus]), of: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, on: 0, bpm: 80, covering: .section(id: chorus.id, name: chorus.name))
        var sections = try journal.sections(of: song)
        switch change {
        case .renamed:
            var refrain = chorus
            refrain.name = "Refrain"
            sections.update(refrain)
        case .removed: sections.remove(chorus.id)
        }
        try journal.setSections(sections, of: song)

        // Act
        let read = try await journal.tempoChartRead(
            of: sam, from: .distantPast, canPlay: [:], asOf: Self.day(1),
            coldRunDaysToPass: Self.coldRunDaysToPass, calendar: Self.calendar)

        // Assert
        #expect(read.held.name(of: TempoLine(song: song, sectionID: chorus.id)) == change.name)
    }

    @Test func aReadWhoseTaskIsCancelledEnds() async throws {
        // Arrange
        let (journal, sam) = try Self.fortyDays()
        let read = Task {
            try await journal.tempoChartRead(
                of: sam, from: .distantPast, canPlay: [:], asOf: Self.day(40),
                coldRunDaysToPass: Self.coldRunDaysToPass, calendar: Self.calendar)
        }

        // Act
        read.cancel()

        // Assert
        await #expect(throws: CancellationError.self) { try await read.value }
    }
}
