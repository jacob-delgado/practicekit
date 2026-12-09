import Foundation
import Practice
import Testing
import Theory

struct MinuteDrillTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let change = ChordChange(
        from: Chord(root: PitchClass(7), quality: .major),
        to: Chord(root: PitchClass(2), quality: .major))

    @Test func nothingChosenCantStart() {
        // Arrange
        var drill = MinuteDrill.none

        // Act & Assert
        #expect(throws: MinuteDrill.Failure.noChange) { try drill.start(at: Self.noon) }
    }

    @Test func aMinuteRunsThenWaitsForItsCount() throws {
        // Arrange
        var drill = MinuteDrill.none
        drill.choose(Self.change)

        // Act
        try drill.start(at: Self.noon, seconds: 60)
        let early = drill.tick(at: Self.noon + 59)
        let over = drill.tick(at: Self.noon + 60)

        // Assert
        #expect(!early)
        #expect(over)
        #expect(drill == .chosen(Self.change, .counting))
    }

    @Test func aHeldMinuteKeepsWhatWasLeft() throws {
        // Arrange: 20 seconds in, held for ten minutes
        var drill = MinuteDrill.chosen(Self.change, .ready)
        try drill.start(at: Self.noon, seconds: 60)
        try drill.hold(at: Self.noon + 20)

        // Act
        let heldTick = drill.tick(at: Self.noon + 600)
        try drill.resume(at: Self.noon + 600)

        // Assert: 40 seconds left once resumed
        #expect(!heldTick)
        #expect(drill.remaining(at: Self.noon + 600) == 40)
        let before = drill.tick(at: Self.noon + 639)
        let after = drill.tick(at: Self.noon + 640)
        #expect(!before)
        #expect(after)
    }

    @Test func savingNeedsTheMinuteOverAndACount() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .ready)

        // Act & Assert
        #expect(throws: MinuteDrill.Failure.notCounting) { try drill.save(12) }
        try drill.start(at: Self.noon, seconds: 60)
        _ = drill.tick(at: Self.noon + 60)
        #expect(throws: MinuteDrill.Failure.negativeCount) { try drill.save(-1) }
        let saved = try drill.save(12)
        #expect(saved == Self.change)
        #expect(drill == .chosen(Self.change, .saved(12)))
    }

    @Test func anotherMinuteStartsAfterSaving() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .saved(12))

        // Act
        try drill.start(at: Self.noon, seconds: 60)

        // Assert
        #expect(drill == .chosen(Self.change, .running(until: Self.noon + 60)))
    }

    @Test func aRunningMinuteCantStartAgainOrBeResumed() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .running(until: Self.noon + 60))

        // Act & Assert
        #expect(throws: MinuteDrill.Failure.notReady) { try drill.start(at: Self.noon) }
        #expect(throws: MinuteDrill.Failure.notHeld) { try drill.resume(at: Self.noon) }
    }

    @Test func choosingAnotherChangeStartsOver() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .running(until: Self.noon + 60))
        let other = ChordChange(
            from: Chord(root: PitchClass(0), quality: .major),
            to: Chord(root: PitchClass(7), quality: .major))

        // Act
        drill.choose(other)

        // Assert
        #expect(drill == .chosen(other, .ready))
        #expect(drill.change == other)
    }

    @Test func aCountInComesBeforeTheMinute() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .ready)

        // Act
        try drill.start(at: Self.noon, seconds: 60, countIn: 2)

        // Assert: the whole minute waits for the count-in's end
        #expect(drill == .chosen(Self.change, .countingIn(until: Self.noon + 2, minute: 60)))
        #expect(drill.countInRemaining(at: Self.noon + 0.5) == 1.5)
        #expect(drill.remaining(at: Self.noon + 0.5) == 60)
    }

    @Test func theMinuteRunsFromTheCountInsEndHoweverLateTheTick() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .ready)
        try drill.start(at: Self.noon, seconds: 60, countIn: 2)

        // Act
        let early = drill.tick(at: Self.noon + 1)
        let late = drill.tick(at: Self.noon + 3)

        // Assert
        #expect(!early && !late)
        #expect(drill == .chosen(Self.change, .running(until: Self.noon + 62)))
        #expect(drill.countInRemaining(at: Self.noon + 3) == nil)
    }

    @Test func aMinuteCountedInIsOverAtItsEnd() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .ready)
        try drill.start(at: Self.noon, seconds: 60, countIn: 2)

        // Act: one tick past both the count-in and the minute
        let over = drill.tick(at: Self.noon + 62)

        // Assert
        #expect(over)
        #expect(drill == .chosen(Self.change, .counting))
    }

    @Test func pausingDuringTheCountInWaitsToBeStartedAgain() throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .ready)
        try drill.start(at: Self.noon, seconds: 60, countIn: 2)

        // Act
        try drill.hold(at: Self.noon + 1)

        // Assert: ready to start again, count-in and all
        #expect(drill == .chosen(Self.change, .ready))
    }

    @Test(arguments: [
        MinuteDrill.Minute.countingIn(until: noon + 2, minute: 60),
        .running(until: noon + 60), .held(remaining: 30),
    ])
    func stoppingEndsTheMinuteWithoutACount(minute: MinuteDrill.Minute) throws {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, minute)

        // Act
        try drill.stop()

        // Assert
        #expect(drill == .chosen(Self.change, .ready))
    }

    @Test(arguments: [MinuteDrill.Minute.ready, .counting, .saved(12)])
    func onlyAMinuteUnderWayStops(minute: MinuteDrill.Minute) {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, minute)

        // Act & Assert
        #expect(throws: MinuteDrill.Failure.notRunning) { try drill.stop() }
        #expect(drill == .chosen(Self.change, minute))
    }

    @Test func restartingStartsTheMinuteOverWithItsCountIn() throws {
        // Arrange: 20 seconds into a minute
        var drill = MinuteDrill.chosen(Self.change, .ready)
        try drill.start(at: Self.noon, seconds: 60)

        // Act
        try drill.restart(at: Self.noon + 20, seconds: 60, countIn: 2)

        // Assert
        #expect(drill == .chosen(Self.change, .countingIn(until: Self.noon + 22, minute: 60)))
    }

    @Test func aMinuteNotUnderWayCantRestart() {
        // Arrange
        var drill = MinuteDrill.chosen(Self.change, .counting)

        // Act & Assert
        #expect(throws: MinuteDrill.Failure.notRunning) {
            try drill.restart(at: Self.noon, seconds: 60, countIn: 2)
        }
    }
}
