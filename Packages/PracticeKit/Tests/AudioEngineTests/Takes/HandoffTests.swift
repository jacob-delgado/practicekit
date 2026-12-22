import AudioEngine
import Testing

/// A value handed to a real-time thread is let go only on the main
/// thread: kept while the real-time side may still hold it, however many
/// hand-offs come between its callbacks.
struct HandoffTests {
    private final class Box: Sendable {}

    /// Two hand-offs in one callback, as a count-in begun again twice in
    /// one turn made: the value the real-time side took is still kept
    /// once it lets go, so its release is never the last.
    @Test func aValueTakenIsKeptThroughTwoHandOffsInOneCallback() {
        // Arrange: A handed over
        let handoff = Handoff<Box>()
        var first: Box? = Box()
        weak var handedFirst = first
        handoff.hand(first)
        first = nil

        // Act: a callback takes A, two hand-offs come, and it ends
        do {
            let held = handoff.take()
            handoff.hand(Box())
            handoff.hand(Box())
            withExtendedLifetime(held) {}
        }

        // Assert
        #expect(handedFirst != nil)
    }

    /// Once the real-time side has taken a later value, it holds the
    /// earlier one no longer, so the next hand-off lets it go.
    @Test func aValueTakenGoesOnceALaterOneIsTakenAndReplaced() {
        // Arrange: A taken, then B handed over and taken
        let handoff = Handoff<Box>()
        var first: Box? = Box()
        weak var handedFirst = first
        handoff.hand(first)
        first = nil
        _ = handoff.take()
        handoff.hand(Box())
        _ = handoff.take()

        // Act
        handoff.hand(Box())

        // Assert
        #expect(handedFirst == nil)
    }

    /// A value the real-time side never took can't be held there, so it
    /// goes as it is replaced.
    @Test func aValueNeverTakenGoesAsItIsReplaced() {
        // Arrange
        let handoff = Handoff<Box>()
        var first: Box? = Box()
        weak var handedFirst = first
        handoff.hand(first)
        first = nil

        // Act
        handoff.hand(Box())

        // Assert
        #expect(handedFirst == nil)
    }

    @Test func theRealTimeSideTakesTheLatest() {
        // Arrange
        let handoff = Handoff<Box>()
        let latest = Box()
        handoff.hand(Box())

        // Act
        handoff.hand(latest)

        // Assert
        #expect(handoff.take() === latest)
    }
}
