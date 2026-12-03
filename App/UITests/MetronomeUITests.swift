import XCTest

final class MetronomeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openMetronome() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.typeKey("m", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Metronome"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testSpaceStartsAndStopsTheMetronome() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act: start
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Stop"].waitForExistence(timeout: 5))

        // Act: stop
        app.typeKey(" ", modifierFlags: [])

        // Assert
        XCTAssertTrue(window.buttons["Start"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTwoAndFourOnlySilencesTheOtherBeats() throws {
        // Arrange
        let app = openMetronome()
        let window = app.windows["Metronome"]

        // Act
        window.buttons["2 and 4 only"].click()

        // Assert
        XCTAssertTrue(window.buttons["Beat 1: silent"].exists)
        XCTAssertTrue(window.buttons["Beat 2: normal"].exists)
    }

    @MainActor
    func testTheMetronomePassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openMetronome()

        // Act & Assert
        try app.auditAccessibility()
    }
}
