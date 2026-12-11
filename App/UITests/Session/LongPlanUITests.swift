import XCTest

/// A plan past half an hour, split by breaks into stretches, each with a
/// job of its own.
final class LongPlanUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The plan's tile for the step titled `title`, as Today shows it:
    /// "Song, 9 minutes, Song A".
    @MainActor
    private func tile(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "\(title), "))
            .firstMatch
    }

    @MainActor
    func testAnHoursPlanPutsTheSongBackTogetherInItsLastStretch() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")

        // Act
        app.descendants(matching: .any)["60 min"].firstMatch.click()

        // Assert: the second stretch plays the whole song through
        XCTAssertTrue(app.staticTexts["Your 1-hour plan"].waitForExistence(timeout: 5))
        let together = tile("Put it back together", in: app)
        XCTAssertTrue(together.waitForExistence(timeout: 5))
        XCTAssertTrue((together.value as? String)?.hasSuffix("Song A, start to finish") == true)
    }

    @MainActor
    func testAnHoursPlanRecallsTheScaleInItsLastStretch() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.chooseDrill("Scale")

        // Act
        app.descendants(matching: .any)["60 min"].firstMatch.click()

        // Assert: the second stretch plays the same scale another way
        let recall = app.staticTexts.matching(
            NSPredicate(format: "value ENDSWITH %@", "box 1: from memory, then phrases")
        ).firstMatch
        XCTAssertTrue(recall.waitForExistence(timeout: 5))
    }

    @MainActor
    func testALongDaysLastScaleStepIsPlayedFromMemoryFirst() throws {
        // Arrange: an hour on Song A and the path's scale, on to the last
        // stretch's scale step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("60 min", drills: ["Scale"])
        let recall = app.staticTexts["From memory, then phrases"]
        for _ in 0..<12 where !recall.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
            _ = recall.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(recall.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["From memory: A minor pentatonic, box 1"].exists)

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert: judged, then the shape shown for the phrases, the same
        // scale's, with no other to choose
        XCTAssertTrue(app.staticTexts["Clean from memory."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["A minor pentatonic"].exists)
        XCTAssertFalse(app.buttons["Choose Scale…"].exists)
        try app.auditAccessibility()
    }
}
