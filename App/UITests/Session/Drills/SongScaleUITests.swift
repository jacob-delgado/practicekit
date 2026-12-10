import XCTest

/// A song's own scale: offered beside the path once its key is confirmed,
/// as the song's Key plays it, and named on its step.
final class SongScaleUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testASongsConfirmedKeyOffersItsScaleAsItPlays() throws {
        // Arrange: a song confirmed in G Mixolydian, played up 2 frets
        let app = FixtureLibrary(songs: ["Song A", "Song Keyed Shifted"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song Keyed Shifted")
        let offer = app.buttons["The Song's Scale (A Mixolydian)"]
        XCTAssertTrue(offer.waitForExistence(timeout: 5))
        // A mode, so the advice and what fits meanwhile come with it
        let meanwhile = "Until then, A major pentatonic fits Song Keyed Shifted."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "value ENDSWITH %@ OR label ENDSWITH %@", meanwhile, meanwhile)
            ).firstMatch.exists)

        // Act: take the offer, and play the session to its scale
        offer.click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        let title = app.staticTexts["A Mixolydian"]
        for _ in 0..<10 where !title.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }

        // Assert: the step is the song's scale, and says so
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let line = app.staticTexts.matching(
            NSPredicate(
                format: "value CONTAINS %@ OR label CONTAINS %@",
                "The scale of Song Keyed Shifted's key.", "The scale of Song Keyed Shifted's key."))
        XCTAssertTrue(line.firstMatch.exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAModesSongOffersThePentatonicThatFitsMeanwhile() throws {
        // Arrange: a song confirmed in G Mixolydian, played up 2 frets
        let app = FixtureLibrary(songs: ["Song A", "Song Keyed Shifted"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song Keyed Shifted")
        let offer = app.buttons["The Song's Pentatonic (A major pentatonic)"]
        XCTAssertTrue(offer.waitForExistence(timeout: 5))

        // Act: take it, and play the session to its scale
        offer.click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        let title = app.staticTexts["A major pentatonic"]
        for _ in 0..<10 where !title.exists {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }

        // Assert: the step is the pentatonic, and says why
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let fits = "A major pentatonic fits Song Keyed Shifted, which is in A Mixolydian."
        let line = app.staticTexts.matching(
            NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", fits, fits))
        XCTAssertTrue(line.firstMatch.exists)
    }
}
