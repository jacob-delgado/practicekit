import XCTest

final class OnlineLookupsUITests: UITestCase {
    /// Launches as a person who hasn't been asked yet.
    @MainActor
    private func launchAsked() -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song A"])
        library.asksAboutOnlineLookups = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].appears(within: 10))
        return app
    }

    /// Settings › General's lyrics switch, for the person practicing.
    @MainActor
    private func openGeneralSettings(in app: XCUIApplication) -> XCUIElement {
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["General"].appears(within: 10))
        app.toolbars.buttons["General"].click()
        let lyrics = app.toggle(named: "Look up lyrics")
        XCTAssertTrue(lyrics.appears(within: 5))
        return lyrics
    }

    @MainActor
    func testTheFirstUseAsksWithBothOffAndPassesTheAudit() throws {
        // Act
        let app = launchAsked()

        // Assert: names each source; nothing is on until they say so
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'itunes.apple.com'"))
                .firstMatch.exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'lrclib.net'"))
                .firstMatch.exists)
        let art = app.toggle(named: "Look up missing cover art")
        let lyrics = app.toggle(named: "Look up lyrics")
        XCTAssertEqual(art.value as? Int, 0)
        XCTAssertEqual(lyrics.value as? Int, 0)
        try app.auditAccessibility()
    }

    /// The way out says what it keeps: "Not Now" read as asking again
    /// later, which it never does.
    @MainActor
    func testLeaveBothOffKeepsBothOffInSettings() throws {
        // Arrange
        let app = launchAsked()

        // Act
        app.buttons["Leave Both Off"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 0)
        XCTAssertEqual(app.toggle(named: "Look up missing cover art").value as? Int, 0)
    }

    @MainActor
    func testWithBothOffReturnTurnsBothOn() throws {
        // Arrange
        let app = launchAsked()
        let offered = app.buttons["Turn On Both"].exists

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(offered)
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 1)
        XCTAssertEqual(app.toggle(named: "Look up missing cover art").value as? Int, 1)
    }

    @MainActor
    func testReturnKeepsBothOffOnceASwitchWasTurnedOff() throws {
        // Arrange: cover art turned on, then off again
        let app = launchAsked()
        app.toggle(named: "Look up missing cover art").click()
        app.toggle(named: "Look up missing cover art").click()

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 0)
        XCTAssertEqual(app.toggle(named: "Look up missing cover art").value as? Int, 0)
    }

    @MainActor
    func testTheChoiceIsKeptInGeneralSettings() throws {
        // Arrange
        let app = launchAsked()

        // Act: lyrics only, then Return for Turn On
        app.toggle(named: "Look up lyrics").click()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        let lyrics = openGeneralSettings(in: app)
        XCTAssertEqual(lyrics.value as? Int, 1)
        XCTAssertEqual(app.toggle(named: "Look up missing cover art").value as? Int, 0)
    }

    @MainActor
    func testEscapeMeansNo() throws {
        // Arrange
        let app = launchAsked()
        app.toggle(named: "Look up lyrics").click()

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, and nothing looked up
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 0)
    }

    @MainActor
    func testAPersonAlreadyAskedIsNotAskedAgain() throws {
        // Arrange
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))

        // Act: someone else practicing, then back
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["People"].click()
        app.buttons["Add Person…"].click()
        app.typeText("Alex")
        app.typeKey(.return, modifierFlags: [])

        // Assert: Alex, new here, is asked
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].appears(within: 10))
    }

    @MainActor
    func testAQuestionAnsweredInOneWindowClosesInTheOther() throws {
        // Arrange: Alex, added in a second window, is asked in both
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.appears(within: 10))
        let front = app.windows.element(boundBy: 0)
        let menu = front.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")).firstMatch
        XCTAssertTrue(menu.appears(within: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        app.sheets.buttons["Add"].click()
        XCTAssertTrue(front.staticTexts["Look Things Up Online?"].appears(within: 10))
        XCTAssertTrue(back.staticTexts["Look Things Up Online?"].appears(within: 10))

        // Act: answered in the new window
        app.typeKey(.escape, modifierFlags: [])

        // Assert: the first window asks no more
        XCTAssertTrue(back.staticTexts["Look Things Up Online?"].disappears(within: 10))
    }

    @MainActor
    func testSomeoneRemovedIsNotAskedAgainInAnyWindow() throws {
        // Arrange: Alex, added in a second window, answers there, which
        // closes the question in the first
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.appears(within: 10))
        let menu = app.windows.element(boundBy: 0).descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")).firstMatch
        XCTAssertTrue(menu.appears(within: 10))
        let first = menu.label
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        app.sheets.buttons["Add"].click()
        XCTAssertTrue(back.staticTexts["Look Things Up Online?"].appears(within: 10))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 10))

        // Act: Alex removed in Settings
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()
        app.buttons["Remove Alex"].click()
        app.sheets.buttons["Remove Alex"].firstMatch.click()
        XCTAssertTrue(app.buttons["Edit Alex"].disappears(within: 10))

        // Assert: the windows back on the first person, the one practicing
        // once Alex is gone, and none asks about Alex again: the question
        // would come from each window's task on who's practicing, a hop
        // after the menu names them, then slide in, and nothing shows that
        // the task ran, so it is watched for two seconds
        XCTAssertTrue(app.descendants(matching: .any)[first].appears(within: 10))
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].staysAway(for: 2))
    }

    /// The question comes with nothing done in the window, so it waits
    /// for the window's own sheet, not the key window's: someone added in
    /// Settings, with the export sheet open in the main window, is asked
    /// there once the export sheet closes, never under it.
    @MainActor
    func testAWindowShowingASheetAsksOnceItCloses() throws {
        // Arrange: answered, and the export sheet open
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            app.staticTexts["Look Things Up Online?"].disappears(within: 5), "answered")
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song open")
        app.typeKey("e", modifierFlags: .command)
        let export = app.staticTexts["Export Practice Mixes"]
        XCTAssertTrue(export.appears(within: 10), "the export sheet open")

        // Act: Alex added in Settings
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10), "Settings open")
        app.toolbars.buttons["People"].click()
        app.buttons["Add Person…"].click()
        app.typeText("Alex")
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["Edit Alex"].appears(within: 10), "Alex added")

        // Assert: not asked under the export sheet, which stays; the
        // question would come from the window's task on who's practicing,
        // a hop after Alex is chosen, so it is watched for two seconds
        XCTAssertTrue(
            app.staticTexts["Look Things Up Online?"].staysAway(for: 2),
            "not asked under the sheet")
        XCTAssertTrue(export.exists, "the export sheet still open")

        // Act: Settings closed, then the export sheet
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].disappears(within: 5), "Settings closed")
        app.typeKey(.escape, modifierFlags: [])

        // Assert: it closes, and Alex is asked
        XCTAssertTrue(export.disappears(within: 5), "the export sheet closes")
        XCTAssertTrue(
            app.staticTexts["Look Things Up Online?"].appears(within: 10), "Alex is asked")
    }

    @MainActor
    func testGeneralSettingsFollowThePersonPracticing() throws {
        // Arrange: the first person turns lyrics on; Alex, added, says Not
        // Now; Settings shows Alex's
        let app = launchAsked()
        app.toggle(named: "Look up lyrics").click()
        app.typeKey(.return, modifierFlags: [])
        let menu = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")).firstMatch
        XCTAssertTrue(menu.appears(within: 10))
        let first = menu.label.replacingOccurrences(of: "Who's practicing: ", with: "")
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        app.buttons["Add"].click()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].appears(within: 10))
        app.typeKey(.escape, modifierFlags: [])
        let lyrics = openGeneralSettings(in: app)
        XCTAssertEqual(lyrics.value as? Int, 0)
        let forAlex = shows(header: "Online, for Alex", in: app)

        // Act: the first person chosen again in the main window
        menu.click()
        app.popovers.buttons[first].click()

        // Assert: Settings shows theirs, and names whose it is
        XCTAssertTrue(forAlex)
        XCTAssertTrue(lyrics.satisfies(within: 10) { $0.value as? Int == 1 })
        XCTAssertTrue(shows(header: "Online, for \(first)", in: app))
    }

    /// Whether Settings › General shows the header `text` within five
    /// seconds, read as its label or its value. Counted afresh each time:
    /// `waitForExistence` kept reading a section header's old words.
    @MainActor
    private func shows(header text: String, in app: XCUIApplication) -> Bool {
        let headers = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", text, text))
        // A query has no isEmpty.
        // swiftlint:disable:next empty_count
        return eventually(within: 5, for: "the header \"\(text)\"") { headers.count > 0 }
    }
}
