import XCTest

/// Launches the app with one song and opens Theory and Cards, where each
/// of the page's suites starts.
@MainActor
func openLearn() -> XCUIApplication {
    let app = FixtureLibrary(songs: ["Song A"]).launch()
    XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
    app.outlines["Songs"].staticTexts["Theory and Cards"].click()
    XCTAssertTrue(app.staticTexts["Theory and Cards"].appears(within: 5))
    return app
}

extension XCUIApplication {
    /// Opens the flash card's deck `name`, first scrolling the page until
    /// its choice is in sight: at the window's first size the next lesson's
    /// line and the Due card can push the decks below its bottom edge,
    /// where a click fails ("Not hittable: RadioButton 'Fretboard'").
    @MainActor
    func chooseDeck(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let deck = radioButtons[name]
        XCTAssertTrue(deck.appears(within: 5), "the \(name) deck", file: file, line: line)
        let page = scrollViews.containing(.radioButton, identifier: name).firstMatch
        for _ in 0..<4 where !page.frame.contains(deck.frame) {
            page.scroll(byDeltaX: 0, deltaY: page.frame.midY - deck.frame.midY)
        }
        XCTAssertTrue(
            page.frame.contains(deck.frame) && deck.isHittable, "the \(name) deck in sight",
            file: file, line: line)
        deck.click()
    }
}
