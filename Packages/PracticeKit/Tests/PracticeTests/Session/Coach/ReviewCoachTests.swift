import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A review's coach: its run through first, rated on its own; after a
/// miss, clean reps in a row of the part looped where it slipped.
struct ReviewCoachTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let verse = SongFocus.Part(id: .verse, name: "Verse", seconds: 0...20)
    private static let bridge = SongFocus.Part(id: .bridge, name: "Bridge", seconds: 40...60)
    /// A run through the whole song, its parts not marked.
    private static let wholeSong = RunThrough.Played(.song(parts: []), atFullSpeed: nil)

    /// A review of 5 minutes, then eyes closed.
    private static func run() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.review, minutes: 5),
                PlannedStep(.eyesClosed(.whole(songA)), minutes: 1),
            ]).approve(),
            at: start)
    }

    @Test func aReviewsCoachTakesItsRunThroughAlone() {
        // Arrange
        var coach = RepCoach(for: PracticeStep.review)
        let awaited = coach.awaitsRunThrough

        // Act
        let recorded = coach.record(.miss)

        // Assert: not one of the reps it counts after
        #expect(awaited)
        #expect(recorded?.run == .runThrough)
        #expect(coach.firstRun == .miss && coach.coldRun == nil)
        #expect(coach.reps.isEmpty && !coach.awaitsRunThrough)
    }

    @Test func aCleanRunThroughLeavesNothingToCount() {
        // Arrange
        var coach = RepCoach(for: PracticeStep.review)

        // Act
        coach.record(.clean)

        // Assert
        #expect(coach.isDone)
    }

    @Test func afterAMissItCountsThreeCleanInARowOfThePartLooped() {
        // Arrange
        var coach = RepCoach(for: PracticeStep.review)
        coach.record(.miss)

        // Act
        for _ in 1...3 { coach.record(.clean) }

        // Assert
        #expect(coach.target == 3)
        #expect(coach.hasPassed)
    }

    @Test func onceTheLoopHoldsTheNextRunIsTheSongOnceMore() {
        // Arrange: missed, then the part looped to 3 clean in a row
        var coach = RepCoach(for: PracticeStep.review)
        coach.record(.miss)
        for _ in 1...3 { coach.record(.clean) }
        let awaited = coach.awaitsOnceMore

        // Act
        let recorded = coach.record(.clean)

        // Assert
        #expect(awaited)
        #expect(recorded?.run == .onceMore)
        #expect(coach.onceMore == .clean)
        #expect(coach.isDone)
    }

    @Test func aMissedOnceMoreGoesBackToTheLoop() {
        // Arrange
        var coach = RepCoach(for: PracticeStep.review)
        coach.record(.miss)
        for _ in 1...3 { coach.record(.clean) }

        // Act
        coach.record(.miss)

        // Assert: 3 clean in a row again before another once more
        #expect(coach.onceMore == .miss)
        #expect(!coach.isDone && !coach.awaitsOnceMore && !coach.hasPassed)
        for _ in 1...3 { coach.record(.clean) }
        #expect(coach.awaitsOnceMore)
    }

    @Test func aReviewsRunIsNotTheFirstRunTheSessionNames() throws {
        // Arrange: the review plays another song first, then the song
        var run = SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.review, minutes: 5),
                PlannedStep(.song(.whole(songA)), minutes: 5),
            ]).approve(),
            at: Self.start)
        try run.record(.clean, runningThrough: Self.wholeSong, countIn: .notUnderWay)
        let afterTheReview = run.namedFirstRunStep

        // Act
        try run.go(to: 1, at: Self.start + 300)
        try run.record(.miss, countIn: .notUnderWay)

        // Assert
        #expect(afterTheReview == nil)
        #expect(run.namedFirstRunStep == 1)
    }

    @Test func aRunThroughMarkedWithoutWhatItPlayedIsRefused() throws {
        // Arrange
        var run = try Self.run()

        // Act & Assert
        #expect(throws: SessionRun.Failure.runThroughUnsaid) {
            try run.record(.miss, countIn: .notUnderWay)
        }
        #expect(run.runThrough?.phase == .awaitingRun)
        #expect(run.coach.firstRun == nil)
    }

    @Test func aMissedRunAsksHowItEndedBeforeAnotherRunCounts() throws {
        // Arrange
        var run = try Self.run()

        // Act
        try run.record(.miss, runningThrough: Self.wholeSong, countIn: .notUnderWay)

        // Assert: Clean and Miss answer the question, marking no run
        #expect(run.runThrough?.phase == .askingIfItKeptGoing)
        #expect(!run.canRecordRep)
        #expect(throws: SessionRun.Failure.asking) { try run.record(.clean, countIn: .notUnderWay) }
    }

    @Test func answeringRatesTheRunAndTheRepsCountAgain() throws {
        // Arrange
        var run = try Self.run()
        try run.record(
            .miss,
            runningThrough: RunThrough.Played(
                .song(parts: [Self.verse, Self.bridge]), atFullSpeed: nil), countIn: .notUnderWay)

        // Act
        try run.answerRunThrough(.stopped)
        try run.runThroughSlipped(in: Self.bridge)

        // Assert
        #expect(run.runThrough?.phase == .rated(.stopped, slippedIn: Self.bridge))
        #expect(run.canRecordRep)
        #expect(try run.record(.clean, countIn: .notUnderWay).run == .rep)
    }

    @Test func onlyAReviewStepHasARunThrough() throws {
        // Arrange
        var run = try Self.run()

        // Act
        try run.go(to: 1, at: Self.start + 60)

        // Assert
        #expect(run.runThrough == nil)
        #expect(throws: SessionRun.Failure.noRunThrough) {
            try run.answerRunThrough(.keptGoing)
        }
    }

    @Test func anAnswerTheRunThroughIsntAskingForIsRefused() throws {
        // Arrange: its run not yet played
        var run = try Self.run()

        // Act & Assert
        #expect(throws: SessionRun.Failure.notAsked) {
            try run.answerRunThrough(.keptGoing)
        }
        #expect(throws: SessionRun.Failure.notAsked) { try run.runThroughSlipped(in: nil) }
        #expect(run.runThrough?.phase == .awaitingRun)
    }

    @Test func aPausedSessionTakesNoAnswer() throws {
        // Arrange
        var run = try Self.run()
        try run.record(.miss, runningThrough: Self.wholeSong, countIn: .notUnderWay)
        try run.pause(at: Self.start + 60)

        // Act & Assert: as a paused session marks no run
        #expect(throws: SessionRun.Failure.notRunning) {
            try run.answerRunThrough(.keptGoing)
        }
        #expect(run.runThrough?.phase == .askingIfItKeptGoing)
    }
}
