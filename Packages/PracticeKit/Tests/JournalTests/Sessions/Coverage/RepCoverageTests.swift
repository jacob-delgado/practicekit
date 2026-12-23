import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// Song A's verse and chorus, as the journal keeps them.
private let verseSection = SongSection(name: "Verse", start: 0, end: 30)
private let chorusSection = SongSection(name: "Chorus", start: 30, end: 45)

/// What a rep covered of its song: the whole song's reps make its tempo
/// line, a section's make that section's, and a plain loop's neither.
@MainActor
struct RepCoverageTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400
    private static let chorus = RepCoverage.section(
        id: chorusSection.id, name: "Chorus")

    /// A journal that knows Song A, with its verse and chorus.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA)
        try journal.setSections(SongSections([verseSection, chorusSection]), of: songA)
        return journal
    }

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
        step plan: SessionStep.Plan = .init(step: .song, minutes: 10),
        by person: Person, in journal: Journal
    ) throws {
        let date = noon + Double(day) * Self.day
        let session = try journal.startSession(
            for: person, song: songA, steps: [plan], at: date, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        for (offset, (bpm, coverage)) in zip(bpms, covering).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: bpm), covering: coverage, in: step,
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

    @Test func aRepKeepsWhatItCoveredAndTheLoopItWasPlayedOver() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: Self.noon, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        let loop = RepLoop(seconds: 30...45, leeway: 2)

        // Act: the chorus looped, then the whole song, the loop left on
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), covering: Self.chorus, over: loop,
            in: step, at: Self.noon + 1)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), covering: .wholeSong, over: loop,
            in: step, at: Self.noon + 2)

        // Assert: the whole song is played over no loop
        #expect(step.orderedReps.map(\.coverage) == [Self.chorus, .wholeSong])
        #expect(step.orderedReps.map(\.loop) == [loop, nil])
    }

    @Test func aRunOfAnotherSongKeepsOnlyWhatIsntTheWholeSong() throws {
        // Arrange: a review, which plays a song of its own
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.review, 10)], at: Self.noon, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)

        // Act
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: step, at: Self.noon + 1)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), covering: .loop, in: step,
            at: Self.noon + 2)

        // Assert
        #expect(step.orderedReps.map(\.coverage) == [nil, .loop])
    }

    @Test func aLoopedSectionsCleanRunsMakeItsLineNotTheSongs() throws {
        // Arrange: five clean over the chorus, looped in a whole-song step
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 95, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs[songA] == nil)
        #expect(
            lines.sections[songA] == [
                SectionTempos(
                    id: chorusSection.id, name: "Chorus",
                    days: [DayTempo(day: Self.onDay(0), bpm: 95)])
            ])
    }

    @Test func aPlainLoopsCleanRunsMakeNoLine() throws {
        // Arrange
        let journal = try Self.journal()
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
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let whole = { (count: Int) in Array(repeating: RepCoverage.wholeSong, count: count) }
        try Self.play(
            [92, 92, 92, 60, 92, 92, 60, 80, 80, 80, 80, 80],
            covering: whole(3) + [.loop] + whole(2) + [.loop] + whole(5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert: five in a row only at 80, not five at 92 around a loop
        #expect(lines.songs[songA] == [DayTempo(day: Self.onDay(0), bpm: 80)])
    }

    @Test func aWholeRunBetweenASectionsRunsStartsItsCountAgain() throws {
        // Arrange: four over the chorus, one whole, one over the chorus
        let journal = try Self.journal()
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

    @Test func wholeRunsInAStepOnAPartAreTheSongs() throws {
        // Arrange: a step on the chorus, its loop cleared to play it all
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 64, count: 5), covering: Array(repeating: .wholeSong, count: 5),
            step: .init(
                step: .song, minutes: 10, item: .section(id: chorusSection.id)),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs[songA]?.map(\.bpm) == [64])
        #expect(lines.sections[songA] == nil)
    }

    @Test func wholeRunsInAStepOnAPartAreTheStepsOwnRuns() throws {
        // Arrange: a step on the chorus passed, as the coach passes it, on
        // five clean runs of the whole song
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 64, count: 5), covering: Array(repeating: .wholeSong, count: 5),
            step: .init(
                step: .song, minutes: 10, item: .section(id: chorusSection.id)),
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
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 80, count: 5), covering: Array(repeating: .loop, count: 5),
            step: .init(
                step: .song, minutes: 10, item: .section(id: chorusSection.id)),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs.isEmpty && lines.sections.isEmpty)
    }

    @Test func aSectionsLineIsNamedAsTheSectionIsNow() throws {
        // Arrange: the chorus, renamed Hook by the next day
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 90, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            by: sam, in: journal)
        var hook = chorusSection
        hook.name = "Hook"
        try journal.setSections(SongSections([verseSection, hook]), of: songA)
        try Self.play(
            Array(repeating: 94, count: 5), covering: Array(repeating: Self.chorus, count: 5),
            day: 1, by: sam, in: journal)

        // Act
        let sections = try Self.lines(for: sam, in: journal).sections[songA]

        // Assert: one line, both days
        #expect(sections?.map(\.name) == ["Hook"])
        #expect(sections?.first?.days.map(\.bpm) == [90, 94])
    }

    @Test func aRunKeepsItsSectionAndNeverTheNameItWasGiven() throws {
        // Arrange: three clean over the chorus, then two more given the
        // name Refrain
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let refrain = RepCoverage.section(id: chorusSection.id, name: "Refrain")
        try Self.play(
            Array(repeating: 90, count: 5),
            covering: Array(repeating: Self.chorus, count: 3) + [refrain, refrain],
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert: five in a row, under the section's name
        #expect(lines.sections[songA]?.map(\.name) == ["Chorus"])
        #expect(lines.sections[songA]?.first?.days.map(\.bpm) == [90])
    }

    @Test func aWeekOfLoopsOnlyHasNoBlockFigure() async throws {
        // Arrange: five clean at 95, each over a loop of the song
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 95, count: 5), covering: Array(repeating: .loop, count: 5),
            by: sam, in: journal)

        // Act
        let week = try #require(
            try await journal.blockWeeks(
                for: sam, at: Self.noon, blockWeeks: 12, goalDays: 5, inARow: 5,
                calendar: Self.calendar
            ).first)

        // Assert: worked on, without a figure
        #expect(week.songs[songA] != nil)
        #expect(week.songs[songA]?.heldBPM == nil)
    }

    @Test func aColdRunOverALoopIsntTheSongs() throws {
        // Arrange: the day's first run, over a loop
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [.init(step: .song, minutes: 10)], at: Self.noon, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 100), covering: .loop, in: step,
            at: Self.noon + 1)
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)

        // Act
        let coldRuns = try journal.coldRuns(
            for: sam, in: DateInterval(start: Self.noon - Self.day, duration: 2 * Self.day))

        // Assert
        #expect(coldRuns[songA] == nil)
    }

    @Test func runsToTheClickAloneHoldNoTempoOfTheSongs() throws {
        // Arrange: five clean at full speed to the click, the song's tracks
        // gone
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(
            Array(repeating: 100, count: 5), covering: Array(repeating: .clickAlone, count: 5),
            by: sam, in: journal)

        // Act
        let lines = try Self.lines(for: sam, in: journal)

        // Assert
        #expect(lines.songs[songA] == nil)
        #expect(lines.sections[songA] == nil)
    }

    @Test func aColdRunToTheClickAloneIsntTheSongsNorOverALoop() async throws {
        // Arrange: the day's first run, clean at full speed to the click
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [.init(step: .song, minutes: 10)], at: Self.noon, calendar: Self.calendar)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: true, tempo: .song(atBPM: 100), guitar: .silent,
            covering: .clickAlone,
            in: step, at: Self.noon + 1)
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)
        let days = DateInterval(start: Self.noon - Self.day, duration: 2 * Self.day)

        // Act
        let coldRuns = try journal.coldRuns(for: sam, in: days)
        let chart = try await journal.tempoChartRead(
            of: sam, from: days.start, canPlay: [:], asOf: days.end, coldRunDaysToPass: 3)

        // Assert
        #expect(coldRuns[songA] == nil)
        #expect(chart.coldRunsOverALoop[songA] == nil)
    }

    @Test func removingAPersonRemovesTheirLoops() async throws {
        // Arrange: Ana's and Sam's runs over the chorus
        let journal = try Self.journal()
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for person in [ana, sam] {
            try Self.play([90], covering: [Self.chorus], by: person, in: journal)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Ana's alone are left
        #expect(try journal.rowCounts()["RepRecord"] == 1)
    }
}
