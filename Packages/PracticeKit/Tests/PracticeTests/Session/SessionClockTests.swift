import Foundation
import Practice
import Testing

struct SessionClockTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func elapsedTimeLeavesOutPauses() {
        // Arrange
        var clock = SessionClock(startedAt: start)

        // Act: 60 s playing, 30 s paused, 90 s playing
        clock.pause(at: start + 60)
        clock.resume(at: start + 90)
        let elapsed = clock.elapsed(at: start + 180)

        // Assert
        #expect(elapsed == 150)
        #expect(clock.paused(at: start + 180) == 30)
    }

    @Test func aPausedClockStandsStill() {
        // Arrange
        var clock = SessionClock(startedAt: start)
        clock.pause(at: start + 60)

        // Act
        let later = clock.elapsed(at: start + 600)

        // Assert
        #expect(later == 60)
        #expect(clock.isPaused)
    }

    @Test func pausingTwiceOrResumingWhileRunningChangesNothing() {
        // Arrange
        var clock = SessionClock(startedAt: start)

        // Act
        clock.resume(at: start + 10)
        clock.pause(at: start + 20)
        clock.pause(at: start + 40)
        clock.resume(at: start + 50)

        // Assert
        #expect(clock.elapsed(at: start + 100) == 70)
    }

    @Test func anEndedClockStandsStillAndCannotBeResumed() {
        // Arrange
        var clock = SessionClock(startedAt: start)
        clock.end(at: start + 300)

        // Act
        clock.resume(at: start + 400)
        clock.pause(at: start + 500)

        // Assert
        #expect(clock.isEnded)
        #expect(clock.elapsed(at: start + 900) == 300)
    }

    @Test func endingWhilePausedLeavesThePauseOut() {
        // Arrange: 100 s practiced, then paused for 50 s
        var clock = SessionClock(startedAt: start)
        clock.pause(at: start + 100)

        // Act
        clock.end(at: start + 150)

        // Assert
        #expect(clock.elapsed(at: start + 999) == 100)
        #expect(clock.paused(at: start + 999) == 50)
    }
}
