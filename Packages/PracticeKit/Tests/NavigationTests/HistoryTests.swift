import Navigation
import Testing

struct HistoryTests {
    @Test func backReturnsToThePreviousScreenAndForwardComesBack() {
        // Arrange
        var history = History(start: "Today")
        history.visit("Songs")
        history.visit("Song A")

        // Act: back twice, then forward once
        history.goBack()
        let afterOneBack = history.current
        history.goBack()
        history.goForward()

        // Assert
        #expect(afterOneBack == "Songs")
        #expect(history.current == "Songs")
        #expect(history.canGoBack && history.canGoForward)
    }

    @Test func visitingAfterGoingBackDropsTheScreensAhead() {
        // Arrange
        var history = History(start: "Today")
        history.visit("Songs")
        history.goBack()

        // Act
        history.visit("Journal")

        // Assert
        #expect(!history.canGoForward)
        #expect(history.current == "Journal")
    }

    @Test func visitingTheCurrentScreenAgainAddsNothing() {
        // Arrange
        var history = History(start: "Today")

        // Act
        history.visit("Today")

        // Assert
        #expect(!history.canGoBack)
    }

    @Test func backAndForwardAtTheEndsDoNothing() {
        // Arrange
        var history = History(start: "Today")

        // Act
        history.goBack()
        history.goForward()

        // Assert
        #expect(history.current == "Today")
    }
}
