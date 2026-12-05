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
}
