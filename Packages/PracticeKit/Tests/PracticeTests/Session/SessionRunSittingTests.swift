import Foundation
import Practice
import Testing

/// What a run knows of the day's other sittings: the song's cold run, and
/// whether it was a sitting at all.
struct SessionRunSittingTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    private static let song = SongFocus.whole(path: "Song A")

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
        let coldRun = try run.record(.miss)
        try run.go(to: 1, at: Self.start + 300)

        // Assert
        #expect(coldRun.wasColdRun)
        #expect(run.coach.awaitsFirstRun && !run.coach.awaitsColdRun)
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
