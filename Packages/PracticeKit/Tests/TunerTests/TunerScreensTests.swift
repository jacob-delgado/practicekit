import Testing
import Tuner

/// The tuner screens sharing one input: it stops with the last to close.
struct TunerScreensTests {
    @Test func theOnlyScreenClosingStopsTheInput() {
        // Arrange
        var screens = TunerScreens()
        screens.opened()

        // Act
        let stops = screens.closed()

        // Assert
        #expect(stops)
    }

    @Test func aScreenClosingWhileAnotherIsOpenKeepsTheInput() {
        // Arrange: the Tuner window open, then the tuner the app opens on
        var screens = TunerScreens()
        screens.opened()
        screens.opened()

        // Act: the tuner the app opens on left
        let stops = screens.closed()

        // Assert
        #expect(!stops)
    }

    @Test func theLastOfSeveralClosingStopsTheInput() {
        // Arrange: two open, one closed
        var screens = TunerScreens()
        screens.opened()
        screens.opened()
        _ = screens.closed()

        // Act
        let stops = screens.closed()

        // Assert
        #expect(stops)
    }

    @Test func aCloseWithNoneOpenLeavesTheNextOpenTheOnlyOne() {
        // Arrange: closed once more than opened
        var screens = TunerScreens()
        _ = screens.closed()
        screens.opened()

        // Act
        let stops = screens.closed()

        // Assert: the screen opened after was the only one
        #expect(stops)
    }
}
