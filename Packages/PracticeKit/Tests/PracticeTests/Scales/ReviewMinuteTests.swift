import Foundation
import Practice
import Testing

struct ReviewMinuteTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aMinuteCountedInRunsFromTheCountInsEndThenIsOver() throws {
        // Arrange
        var minute = ReviewMinute.ready

        // Act
        try minute.start(at: Self.noon, countIn: 3)
        let countingIn = minute.countInRemaining(at: Self.noon + 1)
        let early = minute.tick(at: Self.noon + 62)
        let over = minute.tick(at: Self.noon + 63)

        // Assert
        #expect(countingIn == 2)
        #expect(!early)
        #expect(over)
        #expect(minute == .over)
    }

    @Test func whileCountingInTheWholeMinuteIsLeft() throws {
        // Arrange
        var minute = ReviewMinute.ready

        // Act
        try minute.start(at: Self.noon, countIn: 3)

        // Assert
        #expect(minute.remaining(at: Self.noon + 2) == 60)
        #expect(minute.remaining(at: Self.noon + 13) == 50)
    }

    @Test func aHeldMinuteKeepsWhatWasLeft() throws {
        // Arrange: 20 seconds in, held for ten minutes
        var minute = ReviewMinute.ready
        try minute.start(at: Self.noon)
        try minute.hold(at: Self.noon + 20)

        // Act
        let heldTick = minute.tick(at: Self.noon + 600)
        try minute.resume(at: Self.noon + 600)

        // Assert: 40 seconds left once resumed
        #expect(!heldTick)
        #expect(minute.remaining(at: Self.noon + 600) == 40)
        let before = minute.tick(at: Self.noon + 639)
        let after = minute.tick(at: Self.noon + 640)
        #expect(!before)
        #expect(after)
    }

    @Test func aCountInHeldStartsAgainCountedIn() throws {
        // Arrange
        var minute = ReviewMinute.ready
        try minute.start(at: Self.noon, countIn: 3)

        // Act
        try minute.hold(at: Self.noon + 1)

        // Assert
        #expect(minute == .ready)
    }

    @Test func aMinuteUnderWayOrOverCantStartAgain() throws {
        // Arrange
        var running = ReviewMinute.ready
        try running.start(at: Self.noon)
        var over = ReviewMinute.over

        // Act & Assert
        #expect(throws: ReviewMinute.Failure.notReady) { try running.start(at: Self.noon + 1) }
        #expect(throws: ReviewMinute.Failure.notReady) { try over.start(at: Self.noon) }
    }

    @Test func onlyARunningMinuteHoldsAndOnlyAHeldOneResumes() {
        // Arrange
        var ready = ReviewMinute.ready
        var over = ReviewMinute.over

        // Act & Assert
        #expect(throws: ReviewMinute.Failure.notRunning) { try ready.hold(at: Self.noon) }
        #expect(throws: ReviewMinute.Failure.notRunning) { try over.hold(at: Self.noon) }
        #expect(throws: ReviewMinute.Failure.notHeld) { try ready.resume(at: Self.noon) }
    }

    @Test func noMinuteUnderWayHasNothingLeft() {
        // Act & Assert
        #expect(ReviewMinute.ready.remaining(at: Self.noon) == nil)
        #expect(ReviewMinute.over.remaining(at: Self.noon) == nil)
        #expect(ReviewMinute.ready.countInRemaining(at: Self.noon) == nil)
    }

    /// Stop ends a minute under way, counting in, running or held, with
    /// nothing counted, so Start begins it again.
    @Test(arguments: [
        ReviewMinute.countingIn(until: noon + 3, minute: 60), .running(until: noon + 40),
        .held(remaining: 20),
    ])
    func aMinuteUnderWayStopsBackToReady(minute underWay: ReviewMinute) throws {
        // Arrange
        var minute = underWay

        // Act
        try minute.stop()

        // Assert
        #expect(minute == .ready)
    }

    @Test(arguments: [ReviewMinute.ready, .over])
    func aMinuteNotUnderWayHasNothingToStop(minute notUnderWay: ReviewMinute) {
        // Arrange
        var minute = notUnderWay

        // Act & Assert
        #expect(throws: ReviewMinute.Failure.notRunning) { try minute.stop() }
    }
}
