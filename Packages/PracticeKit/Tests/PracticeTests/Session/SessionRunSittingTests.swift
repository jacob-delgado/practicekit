import Foundation
import Practice
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// What a run knows of the day's other sittings: the song's cold run, and
/// whether it was a sitting at all.
struct SessionRunSittingTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    private static let song = SongFocus.whole(songA)

    /// Warm-up 2 min, song 5 min, eyes closed 1 min.
    private static func run() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.drill(.warmUp), minutes: 2), PlannedStep(.song(song), minutes: 5),
                PlannedStep(.eyesClosed(song), minutes: 1),
            ]).approve(),
            at: start)
    }

    @Test func aSecondSongStepAfterTheColdRunAsksForAWarmFirstRun() throws {
        // Arrange: the song, then the song again later in the session
        var run = SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.song(Self.song), minutes: 5),
                PlannedStep(.song(Self.song), minutes: 5),
            ]).approve(),
            at: Self.start)

        // Act: the cold run in the first, then on to the second
        let coldRun = try run.record(.miss, countIn: .notUnderWay)
        try run.go(to: 1, at: Self.start + 300)

        // Assert
        #expect(coldRun.wasColdRun)
        #expect(run.coach.awaitsFirstRun && !run.coach.awaitsColdRun)
    }

    /// Session Saved names the step that played the day's cold run, not
    /// the first step by place: a person can skip ahead to a later song
    /// step for it and come back to an earlier one warm.
    @Test func theColdRunPlayedOnALaterStepIsTheFirstRunTheSessionNames() throws {
        // Arrange: the song twice, skipped ahead to the second for the
        // cold run
        var run = SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.song(Self.song), minutes: 5),
                PlannedStep(.song(Self.song), minutes: 5),
            ]).approve(),
            at: Self.start)
        try run.go(to: 1, at: Self.start + 10)
        let coldRun = try run.record(.miss, countIn: .notUnderWay)

        // Act: back to the first step, its first run warm
        try run.go(to: 0, at: Self.start + 300)
        let warm = try run.record(.clean, countIn: .notUnderWay)

        // Assert
        #expect(coldRun.wasColdRun && !warm.wasColdRun && warm.wasFirstRun)
        #expect(run.namedFirstRunStep == 1)
    }

    @Test func aSessionAfterTheDaysColdRunAsksForAWarmFirstRun() throws {
        // Arrange
        var run = try Self.run()
        try run.go(to: 1, at: Self.start + 120)

        // Act
        run.coldRunPlayedEarlier()

        // Assert
        #expect(run.coach.awaitsFirstRun && !run.coach.awaitsColdRun)
    }

    /// The song's cold run alone, its own changes, then its reps.
    private static func splitRun() throws -> SessionRun {
        SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.coldRun(song), minutes: 1),
                PlannedStep(.drill(.changes(.fromSong)), minutes: 2),
                PlannedStep(.song(song), minutes: 2),
            ]).approve(),
            at: start)
    }

    @Test func theSongStepAfterItsColdRunAndChangesAsksForAWarmFirstRun() throws {
        // Arrange
        var run = try Self.splitRun()

        // Act: the cold run, the changes, then the song
        let coldRun = try run.record(.clean, countIn: .notUnderWay)
        try run.go(to: 2, at: Self.start + 180)

        // Assert
        #expect(coldRun.wasColdRun)
        #expect(run.coach.awaitsFirstRun && !run.coach.awaitsColdRun)
    }

    @Test func aColdRunStepTakesNoRunAfterItsColdRun() throws {
        // Arrange
        var run = try Self.splitRun()
        let before = run.canRecordRep

        // Act
        try run.record(.miss, countIn: .notUnderWay)

        // Assert: its one run played, Clean and Miss wait for the next step
        #expect(before)
        #expect(!run.canRecordRep)
        #expect(throws: SessionRun.Failure.noReps) { try run.record(.clean, countIn: .notUnderWay) }
    }

    @Test func aSongStepMovedAheadOfItsColdRunTakesTheColdRun() throws {
        // Arrange: the plan edited, the song's reps first
        var run = SessionRun(
            plan: try PlanDraft(suggested: [
                PlannedStep(.song(Self.song), minutes: 4),
                PlannedStep(.coldRun(Self.song), minutes: 1),
            ]).approve(),
            at: Self.start)

        // Act
        let coldRun = try run.record(.miss, countIn: .notUnderWay)
        try run.go(to: 1, at: Self.start + 240)

        // Assert: the cold run step has nothing left to take
        #expect(coldRun.wasColdRun)
        #expect(run.coach.isDone && !run.canRecordRep)
    }

    @Test func aColdRunStepAfterTheDaysColdRunTakesNothing() throws {
        // Arrange
        var run = try Self.splitRun()

        // Act: a later sitting
        run.coldRunPlayedEarlier()

        // Assert: nothing to play
        #expect(run.coach.isDone && !run.canRecordRep)

        // Act: on to the song
        try run.go(to: 2, at: Self.start + 60)

        // Assert: it asks for a warm first run instead
        #expect(run.coach.awaitsFirstRun)
    }

    @Test(arguments: [60.0, 1])
    func aRunStoppedBeforeTheShortestSessionIsAFalseStart(minuteLength: Double) throws {
        // Arrange: a run whose minutes last `minuteLength` seconds
        let shortest = Double(SessionPlan.shortest) * minuteLength
        var run = SessionRun(
            plan: try PlanDraft(suggested: [PlannedStep(.song(Self.song), minutes: 10)]).approve(),
            at: Self.start, minuteLength: minuteLength)

        // Act: paused as long as the shortest session, which isn't practice
        try run.pause(at: Self.start + 1)
        try run.resume(at: Self.start + 1 + shortest)

        // Assert: a false start until it has run the shortest session
        #expect(run.isFalseStart(at: Self.start + 2 * shortest - 1))
        #expect(!run.isFalseStart(at: Self.start + 2 * shortest))
    }
}
