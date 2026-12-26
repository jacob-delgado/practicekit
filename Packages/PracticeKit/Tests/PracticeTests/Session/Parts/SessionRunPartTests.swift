import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A long day's middle step on the part missed most: the part found as it
/// starts, or chosen in it, is what its runs pass on.
struct SessionRunPartTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let verse = SongFocus.Part(id: .verse, name: "Verse", seconds: 10...30)
    private static let overTheVerse = PlayedStretch.section(
        id: .verse, name: "Verse", loop: 8...32)

    /// The song, its cold run played, then the middle step on the part
    /// missed most, on now.
    private static func runOnTheMiddleStep() throws -> SessionRun {
        var run = SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.song(.whole(songA)), minutes: 5),
                PlannedStep(.partMissedMost(.whole(songA)), minutes: 5),
            ]).approve(),
            at: start)
        try run.record(.clean, over: .wholeSong, countIn: .notUnderWay)
        try run.go(to: 1, at: start + 60)
        return run
    }

    @Test func thePartFoundIsWhatTheStepWorksOn() throws {
        // Arrange
        var run = try Self.runOnTheMiddleStep()

        // Act
        try run.workOn(.part(songA, Self.verse))

        // Assert: a warm first run of it next, the day's cold run played
        #expect(run.step.step == .partMissedMost(.part(songA, Self.verse)))
        #expect(run.coach.awaitsFirstRun)
        #expect(!run.coach.awaitsColdRun)
    }

    @Test func cleanRunsOverThePartFoundPassTheStep() throws {
        // Arrange
        var run = try Self.runOnTheMiddleStep()
        try run.workOn(.part(songA, Self.verse))

        // Act: its first run, then five clean over it
        for _ in 0...5 { try run.record(.clean, over: Self.overTheVerse, countIn: .notUnderWay) }

        // Assert
        #expect(run.coach.hasPassed)
    }

    @Test func aPartChosenAfterRunsKeepsThemAndThePassAndCountsAgain() throws {
        // Arrange: the step's first run, then five clean over the whole
        // song, passing it
        var run = try Self.runOnTheMiddleStep()
        for _ in 0...5 { try run.record(.clean, over: .wholeSong, countIn: .notUnderWay) }

        // Act
        try run.workOn(.part(songA, Self.verse))

        // Assert
        #expect(run.coach.hasPassed)
        #expect(run.coach.firstRun == .clean)
        #expect(run.coach.reps.count == 6)
        #expect(run.coach.streak == 0)
    }

    @Test func theDaysColdRunPlayedInTheStepStaysItsWhenAPartIsChosen() throws {
        // Arrange: the step on the part missed most first, its cold run
        // played
        var run = SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.partMissedMost(.whole(songA)), minutes: 5)
            ]).approve(),
            at: Self.start)
        try run.record(.miss, over: .wholeSong, countIn: .notUnderWay)

        // Act
        try run.workOn(.part(songA, Self.verse))

        // Assert
        #expect(run.coach.coldRun == .miss)
        #expect(!run.coach.awaitsFirstRun)
    }

    @Test func onlyTheStepOnThePartMissedMostTakesAPart() throws {
        // Arrange: on the song's own step
        var run = try Self.runOnTheMiddleStep()
        try run.go(to: 0, at: Self.start + 120)

        // Act & Assert
        #expect(throws: SessionRun.Failure.takesNoPart) {
            try run.workOn(.part(songA, Self.verse))
        }
    }
}
