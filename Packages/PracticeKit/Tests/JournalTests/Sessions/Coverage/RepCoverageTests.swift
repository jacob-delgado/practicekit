import Foundation
import Journal
import SwiftData
import Testing

/// What a rep covered of its song: the whole song's reps make its tempo
/// line, a section's make that section's, and a plain loop's neither.
@MainActor
struct RepCoverageTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400
    private static let chorus = RepCoverage.section(id: "chorus-id", name: "Chorus")

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session on Song A on day `day` from noon, its one step
    /// `step`, with a clean warm rep at each of `bpms` covering
    /// `covering`.
    private static func play(
        _ bpms: [Int], covering: [RepCoverage], day: Int = 0,
        step plan: SessionStep.Plan = .init(kind: "song", minutes: 10),
        by person: Person, in journal: Journal
    ) throws {
        let date = noon + Double(day) * Self.day
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: "Song A", steps: [plan], at: date)
        let step = try #require(session.orderedSteps.first)
        for (offset, (bpm, coverage)) in zip(bpms, covering).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: bpm, covering: coverage, in: step,
                at: date + Double(offset + 1))
        }
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    /// `person`'s held tempo lines over the days played.
    private static func lines(for person: Person, in journal: Journal) throws -> HeldTempoLines {
        try journal.heldTempoLines(
            for: person, in: DateInterval(start: noon - Self.day, duration: 10 * Self.day),
            inARow: 5, calendar: calendar)
    }

    private static func onDay(_ day: Int) -> Date {
        calendar.startOfDay(for: noon + Double(day) * Self.day)
    }

    @Test func aLoopedSectionsCleanRunsMakeItsLineNotTheSongs() throws {
        // Arrange: five clean over the chorus, looped in a whole-song step
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 95, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs["Song A"] == nil)
        #expect(
            lines.sections["Song A"] == [
                SectionTempos(
                    id: "chorus-id", name: "Chorus",
                    days: [DayTempo(day: Self.onDay(0), bpm: 95)])
            ])
    }

    @Test func aPlainLoopsCleanRunsMakeNoLine() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 95, count: 5), covering: Array(repeating: .loop, count: 5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs.isEmpty && lines.sections.isEmpty)
    }

    @Test func aLoopBetweenWholeRunsStartsTheirCountAgain() throws {
        // Arrange: three whole at 92, a loop, two whole at 92, a loop, then
        // five whole at 80
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let whole = { (count: Int) in Array(repeating: RepCoverage.wholeSong, count: count) }
        try Self.play(
            [92, 92, 92, 60, 92, 92, 60, 80, 80, 80, 80, 80],
            covering: whole(3) + [.loop] + whole(2) + [.loop] + whole(5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert: five in a row only at 80, not five at 92 around a loop
        #expect(lines.songs["Song A"] == [DayTempo(day: Self.onDay(0), bpm: 80)])
    }

    @Test func aWholeRunBetweenASectionsRunsStartsItsCountAgain() throws {
        // Arrange: four over the chorus, one whole, one over the chorus
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 90, count: 6),
            covering: Array(repeating: Self.chorus, count: 4) + [.wholeSong, Self.chorus],
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.sections.isEmpty)
    }

    @Test func aStepOnAPartIsItsSectionWhenItsRunsWerentMarked() throws {
        // Arrange: a backup from before version 19, which marked no run
        let before = try Journal(url: nil)
        let sam = try before.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 90, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            step: .init(kind: "song", minutes: 10, title: "Song A, Chorus", item: "chorus-id"),
            by: sam, in: before)
        var backup = try before.archive()
        backup.coveredReps = []
        let journal = try Journal(url: nil)
        _ = try journal.restore(backup)

        // Act
        let lines = try Self.lines(for: try #require(try journal.people().first), in: journal)

        // Assert: the part's name, after the song's
        #expect(lines.songs["Song A"] == nil)
        #expect(lines.sections["Song A"]?.map(\.name) == ["Chorus"])
        #expect(lines.sections["Song A"]?.map(\.id) == ["chorus-id"])
    }

    @Test func wholeRunsInAStepOnAPartAreTheSongs() throws {
        // Arrange: a step on the chorus, its loop cleared to play it all
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 64, count: 5), covering: Array(repeating: .wholeSong, count: 5),
            step: .init(kind: "song", minutes: 10, title: "Song A, Chorus", item: "chorus-id"),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs["Song A"]?.map(\.bpm) == [64])
        #expect(lines.sections["Song A"] == nil)
    }

    @Test func wholeRunsInAStepOnAPartAreTheStepsOwnRuns() throws {
        // Arrange: a step on the chorus passed, as the coach passes it, on
        // five clean runs of the whole song
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 64, count: 5), covering: Array(repeating: .wholeSong, count: 5),
            step: .init(kind: "song", minutes: 10, title: "Song A, Chorus", item: "chorus-id"),
            by: sam, in: journal)
        let session = try #require(
            try journal.sessions(
                for: sam, in: DateInterval(start: Self.noon - Self.day, duration: 2 * Self.day)
            ).first)
        let step = try #require(session.orderedSteps.first)

        // Act
        let tally = try journal.tally(of: step)

        // Assert: the step's own five, not a passage apart from it
        #expect(tally.clean == 5)
        #expect(tally.passages.isEmpty)
    }

    @Test func aPlainLoopInAStepOnAPartMakesNoLine() throws {
        // Arrange: a step on the chorus, its loop made two bars smaller
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 80, count: 5), covering: Array(repeating: .loop, count: 5),
            step: .init(kind: "song", minutes: 10, title: "Song A, Chorus", item: "chorus-id"),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs.isEmpty && lines.sections.isEmpty)
    }

    @Test func aSectionsLineIsNamedAsItWasLastPlayed() throws {
        // Arrange: the chorus, renamed Hook by the next day
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let hook = RepCoverage.section(id: "chorus-id", name: "Hook")
        try Self.play(
            Array(repeating: 90, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            by: sam, in: journal)
        try Self.play(
            Array(repeating: 94, count: 5), covering: Array(repeating: hook, count: 5), day: 1,
            by: sam, in: journal)

        // Act
        let sections = try Self.lines(for: sam, in: journal).sections["Song A"]

        // Assert: one line, both days
        #expect(sections?.map(\.name) == ["Hook"])
        #expect(sections?.first?.days.map(\.bpm) == [90, 94])
    }

    @Test func aSectionRenamedMidRunIsStillOneRun() throws {
        // Arrange: three clean over the chorus, then, renamed, two more
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let refrain = RepCoverage.section(id: "chorus-id", name: "Refrain")
        try Self.play(
            Array(repeating: 90, count: 5),
            covering: Array(repeating: Self.chorus, count: 3) + [refrain, refrain],
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert: five in a row, under its new name
        #expect(lines.sections["Song A"]?.map(\.name) == ["Refrain"])
        #expect(lines.sections["Song A"]?.first?.days.map(\.bpm) == [90])
    }

    @Test func aWeekOfLoopsOnlyHasNoBlockFigure() throws {
        // Arrange: five clean at 95, each over a loop of the song
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 95, count: 5), covering: Array(repeating: .loop, count: 5),
            by: sam, in: journal)

        // Act
        let week = try #require(
            try journal.blockWeeks(
                for: sam, at: Self.noon, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: worked on, without a figure
        #expect(week.songs["Song A"] != nil)
        #expect(week.songs["Song A"]?.heldBPM == nil)
    }

    @Test func aColdRunOverALoopIsntTheSongs() throws {
        // Arrange: the day's first run, over a loop
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A",
            steps: [.init(kind: "song", minutes: 10)], at: Self.noon)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempoBPM: 100, covering: .loop, in: step,
            at: Self.noon + 1)
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)

        // Act
        let coldRuns = try journal.coldRuns(
            for: sam, in: DateInterval(start: Self.noon - Self.day, duration: 2 * Self.day))

        // Assert
        #expect(coldRuns["Song A"] == nil)
    }

    @Test func runsToTheClickAloneHoldNoTempoOfTheSongs() throws {
        // Arrange: five clean at full speed to the click, the song's tracks
        // gone
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 100, count: 5), covering: Array(repeating: .clickAlone, count: 5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs["Song A"] == nil)
        #expect(lines.sections["Song A"] == nil)
    }

    @Test func aColdRunToTheClickAloneIsntTheSongsNorOverALoop() throws {
        // Arrange: the day's first run, clean at full speed to the click
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A",
            steps: [.init(kind: "song", minutes: 10)], at: Self.noon)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempoBPM: 100, guitar: .silent, covering: .clickAlone,
            in: step, at: Self.noon + 1)
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)
        let days = DateInterval(start: Self.noon - Self.day, duration: 2 * Self.day)

        // Act
        let coldRuns = try journal.coldRuns(for: sam, in: days)
        let overALoop = try journal.coldRunsOverALoop(for: sam, in: days)

        // Assert
        #expect(coldRuns["Song A"] == nil)
        #expect(overALoop["Song A"] == nil)
    }

    @Test func aVersionEighteenJournalOpensAndKeepsALoop() throws {
        // Arrange: a store written by version 18
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionEighteen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV18.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        try Self.play(
            Array(repeating: 95, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            by: sam, in: journal)

        // Assert
        #expect(try Self.lines(for: sam, in: journal).sections["Song A"]?.count == 1)
    }

    @Test func removingAPersonRemovesTheirLoops() throws {
        // Arrange: Ana's and Sam's runs over the chorus
        let journal = try Journal(url: nil)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for person in [ana, sam] {
            try Self.play([90], covering: [Self.chorus], by: person, in: journal)
        }

        // Act
        try journal.remove(sam)

        // Assert: Ana's alone are left
        #expect(try journal.archive().coveredReps.count == 1)
    }
}
