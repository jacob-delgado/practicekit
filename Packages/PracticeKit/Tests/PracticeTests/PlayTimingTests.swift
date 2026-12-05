import Foundation
import Practice
import Testing

struct PlayTimingTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func playingOutsideASessionIsFreePlayToKeep() {
        // Arrange
        var timing = PlayTiming.off

        // Act
        timing.rigStarted(at: Self.start)
        let kept = timing.rigStopped(at: Self.start + 300)

        // Assert
        #expect(kept == DateInterval(start: Self.start, duration: 300))
        #expect(timing == .off)
    }

    @Test func aRigStartedMidSessionIsntFreePlay() {
        // Arrange: a session on
        var timing = PlayTiming.off
        _ = timing.sessionStarted(at: Self.start)

        // Act
        timing.rigStarted(at: Self.start + 60)
        let kept = timing.rigStopped(at: Self.start + 600)

        // Assert
        #expect(kept == nil)
        #expect(timing == .offInSession)
    }

    @Test func freePlayBeforeASessionIsKeptWhenItStarts() {
        // Arrange
        var timing = PlayTiming.off
        timing.rigStarted(at: Self.start)

        // Act
        let kept = timing.sessionStarted(at: Self.start + 120)

        // Assert
        #expect(kept == DateInterval(start: Self.start, duration: 120))
        #expect(timing == .inSession)
    }

    @Test func playingOnAfterASessionIsFreePlayFromItsEnd() {
        // Arrange: playing in a session
        var timing = PlayTiming.off
        _ = timing.sessionStarted(at: Self.start)
        timing.rigStarted(at: Self.start + 10)

        // Act
        timing.sessionEnded(at: Self.start + 900)
        let kept = timing.rigStopped(at: Self.start + 1_000)

        // Assert: only the time after the session
        #expect(kept == DateInterval(start: Self.start + 900, duration: 100))
    }

    @Test func aSessionEndingWithTheRigOffLeavesItOff() {
        // Arrange
        var timing = PlayTiming.off
        _ = timing.sessionStarted(at: Self.start)

        // Act
        timing.sessionEnded(at: Self.start + 600)

        // Assert
        #expect(timing == .off)
    }
}
