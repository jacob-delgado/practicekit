import XCTest

/// The bar's click while the metronome can't reach the speakers: No Click
/// Sound, ⌘K and the Metronome window they open when trying again fails.
final class ClickUnheardUITests: UITestCase {
    @MainActor
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.groups["PlayerBar"] }

    /// A click that couldn't reach the speakers as the app opened says so
    /// in the bar, No Click Sound, and its tempo with it; pressed, it tries
    /// the click again, which plays, with no window to go through. Under
    /// UI test the first player made is the hook's to refuse
    /// (`metronomeUnavailableAtFirst`); the bar's reading of the
    /// metronome's problem (`Click.whyUnheard`) and its press
    /// (`Click.startTryingAgain`) are this test's to check, as the app
    /// target has no unit tests.
    @MainActor
    func testNoClickSoundTriesTheClickAgainAndStartsIt() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.metronomeUnavailableAtFirst = true
        let app = library.launch()
        let unheard = bar(app).buttons["No Click Sound"]
        XCTAssertTrue(unheard.appears(within: 10), "the bar says the click can't play")
        XCTAssertFalse(
            bar(app).buttons.matching(NSPredicate(format: "label BEGINSWITH 'Click off'"))
                .firstMatch.exists, "the tempo never says the click is only off")

        // Act
        unheard.click()

        // Assert: clicking, no window opened for it
        XCTAssertTrue(
            bar(app).buttons["Stop the Click"].appears(within: 5), "the click starts at once")
        XCTAssertFalse(app.windows["Metronome"].exists, "nothing to show why")
    }

    /// ⌘K with a click that couldn't reach the speakers reads Start the
    /// Click… in the Playback menu, tries the click again and starts it.
    @MainActor
    func testCommandKTriesTheClickAgainAndStartsIt() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.metronomeUnavailableAtFirst = true
        let app = library.launch()
        XCTAssertTrue(
            bar(app).buttons["No Click Sound"].appears(within: 10),
            "the bar says the click can't play")
        XCTAssertEqual(
            app.enabledItems(in: "Playback", of: ["Start the Click…"]), ["Start the Click…"],
            "the menu item says it may open a window")

        // Act
        app.typeKey("k", modifierFlags: .command)

        // Assert
        XCTAssertTrue(
            bar(app).buttons["Stop the Click"].appears(within: 5), "the click starts at once")
    }

    /// A click that still can't reach the speakers, tried again by No
    /// Click Sound or ⌘K, opens the Metronome window on why, saying it
    /// was tried again, VoiceOver's focus on it (unseen here), with Try
    /// Again in Start's place.
    @MainActor
    func testAClickThatStillCantPlayOpensTheMetronomeOnWhy() throws {
        // Arrange: no metronome player can reach the speakers
        var library = FixtureLibrary(songs: ["Song A"])
        library.metronomeUnavailable = true
        let app = library.launch()
        let unheard = bar(app).buttons["No Click Sound"]
        XCTAssertTrue(unheard.appears(within: 10), "the bar says the click can't play")

        // Act: No Click Sound
        unheard.click()

        // Assert: the window, on why, Try Again in Start's place
        let window = app.windows["Metronome"]
        XCTAssertTrue(
            window.buttons["Try Again"].appears(within: 10), "the window offers Try Again")
        XCTAssertTrue(
            window.staticTexts[
                "Trying again didn't work. The metronome could not reach your speakers or "
                    + "headphones. Check Sound settings, then try again."
            ].exists, "the sentence says the click was tried again")
        XCTAssertTrue(window.buttons["Open Sound Settings"].exists, "and Sound settings")
        XCTAssertFalse(window.buttons["Start the Click"].exists, "no Start that can't start")

        // Act: closed, then ⌘K
        window.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(window.disappears(within: 5), "the window closed")
        app.typeKey("k", modifierFlags: .command)

        // Assert: open again on why, Space trying again there too
        XCTAssertTrue(
            app.windows["Metronome"].buttons["Try Again"].appears(within: 10),
            "⌘K, refused again, opens the window")
        XCTAssertEqual(
            app.enabledItems(in: "Playback", of: ["Try the Click Again"]),
            ["Try the Click Again"], "Space tries again in the window")
    }
}
