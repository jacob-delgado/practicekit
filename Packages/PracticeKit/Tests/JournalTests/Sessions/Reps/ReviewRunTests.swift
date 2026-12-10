import Foundation
import Journal
import Testing

/// A review plays its song once through: its first run is rated Clean or
/// Miss, and a miss keeps whether it kept going or stopped, and where it
/// slipped.
@MainActor
struct ReviewRunTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let bridge = ReviewRun.Part(id: "bridge-id", name: "Bridge")

    /// `person`'s session at `date` reviewing the song `item`, its runs
    /// `runs` (clean or not): the review step.
    private static func review(
        _ item: String, runs: [Bool], by person: Person, in journal: Journal, at date: Date = noon
    ) throws -> SessionStep {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: "Song A",
            steps: [SessionStep.Plan(kind: "review", minutes: 10, title: "A song", item: item)],
            at: date)
        let step = try #require(session.orderedSteps.first)
        for (offset, clean) in runs.enumerated() {
            try journal.recordRep(
                clean: clean, coldRun: false, tempoBPM: 80, in: step,
                at: date + Double(offset + 1) * 60)
        }
        return step
    }

    @Test func aReviewKeepsHowItsRunEndedAndWhereItSlipped() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review("song:Song B", runs: [false], by: sam, in: journal)

        // Act
        try journal.recordRunThrough(.stopped, slippedIn: Self.bridge, in: step)

        // Assert
        #expect(
            try journal.reviewRuns(for: sam) == [
                ReviewRun(
                    item: "song:Song B", playedAt: Self.noon + 60, ending: .stopped,
                    slippedIn: Self.bridge)
            ])
    }

    @Test func aReviewsTallyLeadsWithItsRunThroughThenCountsTheRepsAfter() throws {
        // Arrange: with the guitar off, a miss that kept going, slipped in
        // the bridge; then two clean reps of it, slower
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review("song:Song B", runs: [], by: sam, in: journal)
        try journal.recordRep(
            clean: false, coldRun: false, tempoBPM: 92, guitar: .silent, in: step,
            at: Self.noon + 60)
        try journal.recordRunThrough(.keptGoing, slippedIn: Self.bridge, in: step)
        for offset in 2...3 {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: 82, in: step,
                at: Self.noon + Double(offset) * 60)
        }

        // Act
        let tally = try journal.tally(of: step)

        // Assert
        #expect(
            tally.line
                == "once through at 92 BPM, guitar off: miss, kept going, slipped in the Bridge; "
                + "2 clean at 82 BPM, 0 misses")
    }

    @Test func aCleanRunThroughIsAllAReviewsLineSays() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review("song:Song B", runs: [true], by: sam, in: journal)

        // Act
        let tally = try journal.tally(of: step)

        // Assert
        #expect(tally.line == "once through at 80 BPM: clean")
    }

    @Test func onlyAReviewsFirstRunIsItsRun() throws {
        // Arrange: kept going, then the part looped clean
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.review("song:Song B", runs: [false, true, true], by: sam, in: journal)

        // Act
        try journal.recordRunThrough(.keptGoing, slippedIn: nil, in: step)

        // Assert
        #expect(try journal.reviewRuns(for: sam).map(\.ending) == [.keptGoing])
    }

    @Test(arguments: [(true, ReviewRun.Ending.clean), (false, .keptGoing)])
    func aRunWithNoEndingKeptReadsAsItsMark(clean: Bool, ending: ReviewRun.Ending) throws {
        // Arrange: a miss from before endings were kept said nothing of
        // stopping
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.review("song:Song B", runs: [clean], by: sam, in: journal)

        // Act
        let runs = try journal.reviewRuns(for: sam)

        // Assert
        #expect(runs.map(\.ending) == [ending])
        #expect(runs.map(\.slippedIn) == [nil])
    }

    @Test func reviewsComeOldestFirstAndNotAnotherPersons() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.review(
            "song:Song C", runs: [true], by: sam, in: journal, at: Self.noon + 86_400)
        _ = try Self.review("song:Song B", runs: [true], by: sam, in: journal)
        _ = try Self.review("song:Song D", runs: [true], by: ana, in: journal)
        _ = try Self.review("song:Song E", runs: [], by: sam, in: journal)

        // Act
        let runs = try journal.reviewRuns(for: sam)

        // Assert: a review never played has no run
        #expect(runs.map(\.item) == ["song:Song B", "song:Song C"])
    }

    @Test func removingAPersonRemovesTheirReviewsEndings() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let anasStep = try Self.review("song:Song B", runs: [false], by: ana, in: journal)
        let samsStep = try Self.review("song:Song B", runs: [false], by: sam, in: journal)
        try journal.recordRunThrough(.stopped, slippedIn: nil, in: anasStep)
        try journal.recordRunThrough(.stopped, slippedIn: nil, in: samsStep)

        // Act
        try journal.remove(sam)

        // Assert: Ana's alone is left
        #expect(try journal.archive().runThroughEndings.count == 1)
        #expect(try journal.reviewRuns(for: ana).map(\.ending) == [.stopped])
    }
}
