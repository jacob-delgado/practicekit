import Testing
import Tuner

/// The tuner screens sharing one input: the first to open starts it, once,
/// and it stops with the last to close.
struct TunerScreensTests {
    @Test func theFirstScreenToOpenStartsTheInput() {
        // Arrange
        var screens = TunerScreens()

        // Act
        let starts = screens.open()

        // Assert
        #expect(starts)
        #expect(screens.isStarting)
    }

    @Test func aScreenOpeningWhileTheInputStartsStartsNothing() {
        // Arrange: the Tuner window asking for the microphone
        var screens = TunerScreens()
        _ = screens.open()

        // Act: the Tune step opens before the answer
        let starts = screens.open()

        // Assert: one start, one tap on the input
        #expect(!starts)
    }

    @Test func aScreenOpeningOnAHeardInputStartsNothing() {
        // Arrange
        var screens = TunerScreens()
        _ = screens.open()
        screens.finishStart(hearing: true)

        // Act
        let starts = screens.open()

        // Assert
        #expect(!starts)
    }

    @Test func theLastScreenClosingWhileTheInputStartsLeavesItOff() {
        // Arrange: the only screen asking for the microphone
        var screens = TunerScreens()
        _ = screens.open()

        // Act: closed before the answer
        let stops = screens.close()

        // Assert: nothing to stop, and the answer starts nothing
        #expect(!stops)
        #expect(!screens.isStarting)
    }

    @Test func aStartAnsweredAfterAnotherBeganGoesOnOnce() {
        // Arrange: a screen closed during its start, another opened, and
        // the first start answered and heard
        var screens = TunerScreens()
        _ = screens.open()
        _ = screens.close()
        _ = screens.open()
        screens.finishStart(hearing: true)

        // Act: the second start answered
        let goesOn = screens.isStarting

        // Assert
        #expect(!goesOn)
    }

    @Test func aStartThatFailedIsTriedAgainByTheNextScreen() {
        // Arrange: the microphone refused
        var screens = TunerScreens()
        _ = screens.open()
        screens.finishStart(hearing: false)

        // Act
        let starts = screens.open()

        // Assert
        #expect(starts)
    }

    @Test func theOnlyScreenClosingStopsTheInput() {
        // Arrange
        var screens = TunerScreens()
        _ = screens.open()
        screens.finishStart(hearing: true)

        // Act
        let stops = screens.close()

        // Assert
        #expect(stops)
    }

    @Test func aScreenClosingWhileAnotherIsOpenKeepsTheInput() {
        // Arrange: the Tuner window open, then the tuner the app opens on
        var screens = TunerScreens()
        _ = screens.open()
        screens.finishStart(hearing: true)
        _ = screens.open()

        // Act: the tuner the app opens on left
        let stops = screens.close()

        // Assert
        #expect(!stops)
    }

    @Test func theLastOfSeveralClosingStopsTheInput() {
        // Arrange: two open, one closed
        var screens = TunerScreens()
        _ = screens.open()
        screens.finishStart(hearing: true)
        _ = screens.open()
        _ = screens.close()

        // Act
        let stops = screens.close()

        // Assert
        #expect(stops)
    }

    @Test func aCloseWithNoneOpenLeavesTheNextOpenTheOnlyOne() {
        // Arrange: closed once more than opened
        var screens = TunerScreens()
        _ = screens.close()
        _ = screens.open()
        screens.finishStart(hearing: true)

        // Act
        let stops = screens.close()

        // Assert: the screen opened after was the only one
        #expect(stops)
    }
}
