import AudioEngine
import Testing

struct HandoffTests {
    private final class Box: Sendable {}

    @Test func aValueReplacedIsKeptUntilTheNextHandOff() {
        // Arrange: A handed over, then B in its place
        let handoff = Handoff<Box>()
        var first: Box? = Box()
        weak var handedFirst = first
        handoff.hand(first)
        first = nil
        handoff.hand(Box())
        let keptAfterB = handedFirst != nil

        // Act
        handoff.hand(Box())

        // Assert: the real-time thread may still hold A for one callback
        // after B, so A goes only once C has come
        #expect(keptAfterB)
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
