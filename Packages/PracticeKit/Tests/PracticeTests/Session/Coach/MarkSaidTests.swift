import Foundation
import Practice
import PracticeVocabulary
import Testing

/// What VoiceOver hears as Clean or Miss is marked: the mark, by the run
/// it was, and the count where the run goes toward it, as the dots read
/// it, for someone who can't see the coach's line or its dots change.
struct MarkSaidTests {
    private static let bridge = SongFocus.Part(id: .bridge, name: "Bridge", seconds: 40...60)

    @Test(arguments: [
        (CoachStage.scaleFromMemory, Rep.clean, "From memory: clean."),
        (.firstRun(.cold), .miss, "Cold run: miss."),
        (.runThrough(.run), .miss, "Run through: miss."),
        (.awaitingOnceMore(slippedIn: bridge), .clean, "Once more: clean."),
    ])
    func aRunJudgedOnItsOwnIsSaidByWhatItWas(stage: CoachStage, rep: Rep, said: String) {
        // Act
        let words = stage.markSaid(rep, count: .notCounted)

        // Assert: no count, which the run isn't one of
        #expect(words == said)
    }

    @Test(arguments: [
        (CoachStage.counting, Rep.clean, 3, "Clean: 3 clean in a row, 2 to go."),
        (.counting, .miss, 0, "Miss: 5 clean in a row to go."),
        (.counting, .clean, 5, "Clean: 5 clean in a row."),
        (.firstRun(.warm), .clean, 1, "First run: clean. 1 clean in a row, 4 to go."),
        (
            .loopingTheSlip(slippedIn: bridge, after: .runThrough), .clean, 2,
            "Clean: 2 clean in a row, 3 to go."
        ),
    ])
    func aRunTowardTheCountSaysTheCountItLeaves(
        stage: CoachStage, rep: Rep, cleanInARow: Int, said: String
    ) {
        // Act
        let words = stage.markSaid(rep, count: .inARow(cleanInARow, of: 5))

        // Assert
        #expect(words == said)
    }

    @Test(arguments: [
        CoachStage.runThrough(.ifItKeptGoing), .runThrough(.whereItSlipped(among: [bridge])),
        .done(.coldRunAlone), .done(.reviewed(.cleanThrough)), .freePlay,
    ])
    func noRunMarkedSaysNothing(stage: CoachStage) {
        // Act
        let words = stage.markSaid(.clean, count: .notCounted)

        // Assert
        #expect(words == nil)
    }

    /// A review stopped in the bridge, its run through rated, looped
    /// clean `clean` times.
    private static func reviewLooped(clean: Int) throws -> SessionRun {
        var run = SessionRun(
            plan: try PlanDraft(suggested: [PlannedStep(.review, minutes: 5)]).approve(),
            at: Date(timeIntervalSinceReferenceDate: 1_000))
        let played = RunThrough.Played(.song(parts: [bridge]), atFullSpeed: 92)
        try run.record(.miss, runningThrough: played, countIn: .notUnderWay)
        try run.answerRunThrough(.stopped)
        try run.runThroughSlipped(in: bridge)
        for _ in 0..<clean { try run.record(.clean, countIn: .notUnderWay) }
        return run
    }

    @Test func aCleanOnAReviewsLoopSaysTheCountItMade() throws {
        // Arrange: looped clean once, of the 3 that hold it
        var run = try Self.reviewLooped(clean: 1)
        let marked = CoachStage(of: run, scale: .runsInARow)

        // Act
        let recorded = try run.record(.clean, countIn: .notUnderWay)
        let words = marked.markSaid(.clean, count: run.coach.count(after: recorded))

        // Assert
        #expect(words == "Clean: 2 clean in a row, 1 to go.")
    }

    /// The clean that holds the loop moves the coach on to the run once
    /// more, whose line says the count and what comes next: the mark is
    /// said alone, never the count the next stage starts from.
    @Test func theCleanThatHoldsAReviewsLoopLeavesTheCountToTheRunOnceMoresLine() throws {
        // Arrange: looped clean twice
        var run = try Self.reviewLooped(clean: 2)
        let marked = CoachStage(of: run, scale: .runsInARow)

        // Act: the third, which holds it
        let recorded = try run.record(.clean, countIn: .notUnderWay)
        let words = marked.markSaid(.clean, count: run.coach.count(after: recorded))

        // Assert: not "Clean: 3 clean in a row to go."
        #expect(run.coach.awaitsOnceMore)
        #expect(recorded.cleanInARow == 3)
        #expect(words == "Clean.")
    }

    /// The run once more is judged on its own, and the coach then shows
    /// how it went: missed, back to the loop; clean, on to the next step.
    /// That line is said after the mark, as the count would be.
    @Test(arguments: [
        (
            Rep.miss, "Once more: miss.",
            CoachStage.loopingTheSlip(slippedIn: bridge, after: .onceMoreMissed)
        ),
        (.clean, "Once more: clean.", .done(.reviewed(.cleanOnceMore))),
    ])
    func aRunOnceMoreLeavesTheCountToTheLineShownAfterIt(
        rep: Rep, said: String, after: CoachStage
    ) throws {
        // Arrange: the loop held, the run once more asked for
        var run = try Self.reviewLooped(clean: 3)
        let marked = CoachStage(of: run, scale: .runsInARow)

        // Act
        let recorded = try run.record(rep, countIn: .notUnderWay)
        let count = run.coach.count(after: recorded)

        // Assert
        #expect(marked == .awaitingOnceMore(slippedIn: Self.bridge))
        #expect(CoachStage(of: run, scale: .runsInARow) == after)
        #expect(count == .inTheLineShown)
        #expect(marked.markSaid(rep, count: count) == said)
    }

    @Test func theCleanThatPassesAStepSaysThePass() {
        // Arrange: a warm-up, four clean in a row
        var coach = RepCoach(for: .warmUp)
        for _ in 1...4 { coach.record(.clean) }

        // Act
        let recorded = coach.record(.clean)
        let words = recorded.map {
            CoachStage.counting.markSaid(.clean, count: coach.count(after: $0))
        }

        // Assert
        #expect(recorded?.passed == true)
        #expect(words == "Clean. Passed: 5 clean in a row.")
    }

    /// After the pass the coach shows it standing above the dots: a mark
    /// that leaves them short of the number says so, never "5 clean in a
    /// row to go", which reads as the pass lost.
    @Test(arguments: [
        ([Rep.miss], "Miss. Passed: 5 clean in a row."),
        ([.miss, .clean], "Clean. Passed: 5 clean in a row."),
    ])
    func aMarkAfterThePassThatLeavesTheCountShortSaysThePassStands(
        reps: [Rep], said: String
    ) throws {
        // Arrange: a warm-up passed, five clean in a row
        var run = SessionRun(
            plan: try PlanDraft(suggested: [PlannedStep(.drill(.warmUp), minutes: 5)]).approve(),
            at: Date(timeIntervalSinceReferenceDate: 1_000))
        for _ in 1...5 { try run.record(.clean, countIn: .notUnderWay) }
        for rep in reps.dropLast() { try run.record(rep, countIn: .notUnderWay) }
        let marked = CoachStage(of: run, scale: .runsInARow)
        let last = try #require(reps.last)

        // Act
        let recorded = try run.record(last, countIn: .notUnderWay)
        let words = marked.markSaid(last, count: run.coach.count(after: recorded))

        // Assert
        #expect(run.coach.hasPassed)
        #expect(words == said)
    }

    @Test func aCleanAfterThePassCountsOn() {
        // Arrange: a warm-up passed
        var coach = RepCoach(for: .warmUp)
        for _ in 1...5 { coach.record(.clean) }

        // Act
        let recorded = coach.record(.clean)
        let words = recorded.map {
            CoachStage.counting.markSaid(.clean, count: coach.count(after: $0))
        }

        // Assert: passed before it, not by it; the count goes on, as
        // the dots read it
        #expect(recorded?.passed == false)
        #expect(words == "Clean: 6 clean in a row.")
    }

    /// Five clean on a loop fill the dots but don't pass a song step: the
    /// line in the count's place says what they're worth, not the count.
    @Test func theCleanThatFillsTheDotsOnALoopLeavesTheCountToItsLine() {
        // Arrange: a song step past its cold run, four clean on a loop
        let loop = PlayedStretch.loop(LoopedPassage(seconds: 10...14, leeway: 2))
        var coach = RepCoach(for: .song(.whole(SongID())))
        coach.record(.miss)
        for _ in 1...4 { coach.record(.clean, over: loop) }

        // Act
        let recorded = coach.record(.clean, over: loop)
        let count = recorded.map { coach.count(after: $0) }

        // Assert
        #expect(count == .inTheLineShown)
        #expect(count.map { CoachStage.counting.markSaid(.clean, count: $0) } == "Clean.")
    }
}
