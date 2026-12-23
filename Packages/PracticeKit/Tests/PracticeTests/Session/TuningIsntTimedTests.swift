import Foundation
import Practice
import PracticeVocabulary
import Testing

/// Tuning readies the guitar for practice and isn't practice: the minutes
/// chosen all go to the steps after it, and the Tune step has none, so no
/// countdown, no chime and no pace, and the session's clock leaves its
/// time out.
struct TuningIsntTimedTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)
    private static let song = SongFocus.whole(SongID())

    /// Tune, then warm-up 2 min and song 5 min.
    private static func run() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.tune, minutes: 0), PlannedStep(.drill(.warmUp), minutes: 2),
                PlannedStep(.song(song), minutes: 5),
            ]).approve(),
            at: start)
    }

    @Test(arguments: [6, 10, 15, 30, 45, 60, 120])
    func theMinutesChosenAllGoToPracticeNoneToTune(minutes: Int) throws {
        // Arrange
        var focus = PracticeFocus()
        focus.choose(Self.song)
        try focus.choose(.warmUp)

        // Act
        let plan = try SessionPlan.suggest(minutes: minutes, focus: focus)

        // Assert
        let tune = try #require(plan.first { $0.step == .tune })
        #expect(tune.minutes == 0)
        #expect(plan.filter { $0.step != .tune }.allSatisfy { $0.minutes >= 1 })
        #expect(plan.map(\.minutes).reduce(0, +) == minutes)
    }

    @Test func tuneTakesNoMinutesInAnEditedPlan() throws {
        // Arrange
        var draft = PlanDraft(suggested: [PlannedStep(.drill(.warmUp), minutes: 5)])

        // Act
        let tune = try draft.add(.tune, minutes: 3)

        // Assert
        #expect(draft.steps.first { $0.id == tune }?.minutes == 0)
        #expect(draft.totalMinutes == 5)
        #expect(throws: PlanDraft.EditError.notTimed) { try draft.setMinutes(2, of: tune) }
    }

    @Test func tuneHasNoCountdownAndNeverChimes() throws {
        // Arrange
        var run = try Self.run()

        // Act & Assert: three minutes on Tune
        #expect(run.remaining(at: Self.start + 180) == nil)
        #expect(!run.isChimeDue(at: Self.start + 180))
        #expect(run.tick(at: Self.start + 180) == nil)
    }

    @Test func theSessionsClockLeavesTuningOut() throws {
        // Arrange
        var run = try Self.run()

        // Act: two minutes tuning, then a minute on the warm-up
        try run.go(to: 1, at: Self.start + 120)

        // Assert
        #expect(run.elapsed(at: Self.start + 60) == 0)
        #expect(run.elapsed(at: Self.start + 180) == 60)
    }

    @Test func aSessionThatMostlyTunedIsAFalseStart() throws {
        // Arrange
        var run = try Self.run()

        // Act: ten minutes tuning, then two on the warm-up
        try run.go(to: 1, at: Self.start + 600)

        // Assert
        #expect(run.isFalseStart(at: Self.start + 720))
    }

    @Test func tuneIsntPaced() throws {
        // Arrange
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 120)
        try run.go(to: 2, at: Self.start + 240)

        // Act
        try run.finish(at: Self.start + 540)

        // Assert
        #expect(run.pacedSeconds == [nil, 120, 300])
    }
}
