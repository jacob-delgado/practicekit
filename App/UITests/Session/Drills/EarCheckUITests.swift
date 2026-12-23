import XCTest

/// A mode's ear check in the scale step: graded, answered by button, key
/// or the Answer menu, missed with what to listen for, and ended when
/// another scale is chosen.
final class EarCheckUITests: UITestCase {
    @MainActor
    func testTheEarCheckIsGradedAndGivesTheClickBack() throws {
        // Arrange: G Mixolydian's step, its click started
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(on: "G", "Mixolydian")
        let bar = app.groups["PlayerBar"]
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 10))
        let ear = app.groups["Ear check"]

        // Act: start it, then answer each of the ten rounds right
        ear.buttons["Start the Ear Check"].click()
        let asking = ear.staticTexts["Round 1 of 10: which did you hear? 0 right so far."]
            .appears(within: 5)
        let clickTaken = bar.buttons["Start the Click"].exists
        try app.auditAccessibility()
        for _ in 0..<10 { ear.buttons["ear-right-choice"].click() }

        // Assert: it took the click while it played, passed, said the last
        // round right, and gave the click back
        XCTAssertTrue(asking)
        XCTAssertTrue(clickTaken)
        XCTAssertTrue(ear.staticTexts["Ear: 10 of 10 right. Passed."].appears(within: 5))
        XCTAssertTrue(ear.saying(beginning: "Round 10: right, that was G ").exists)
        XCTAssertTrue(ear.buttons["Check Again"].exists, "passed, not offered as if not started")
        XCTAssertFalse(ear.buttons["Start the Ear Check"].exists)
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
    }

    /// Along the way, a round is answered from the Answer menu, which
    /// names each answer under its key, and one by its key, as a hand on
    /// the guitar answers it.
    @MainActor
    func testAnEarCheckStartedOnOneModeEndsWhenAnotherIsChosen() throws {
        // Arrange: G Mixolydian's ear check started
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(on: "G", "Mixolydian")
        let ear = app.groups["Ear check"]
        XCTAssertTrue(ear.buttons["Start the Ear Check"].appears(within: 10))
        ear.buttons["Start the Ear Check"].click()
        XCTAssertTrue(ear.buttons["ear-right-choice"].appears(within: 5))

        // Act: round 1 answered from the Answer menu
        let answerMenu = app.menuBars.menuBarItems["Answer"]
        answerMenu.click()
        let mixolydian = answerMenu.menuItems["G Mixolydian"]
        XCTAssertTrue(mixolydian.appears(within: 5), "G Mixolydian, in the Answer menu")
        XCTAssertTrue(mixolydian.isEnabled, "G Mixolydian, offered while a round asks")
        mixolydian.click()

        // Assert: on to round 2, round 1 said
        XCTAssertTrue(
            ear.saying(beginning: "Round 2 of 10: which did you hear?").appears(within: 5))
        XCTAssertTrue(ear.saying(beginning: "Round 1: ").exists)

        // Act: round 2 answered by its key, 2 for G Mixolydian
        app.typeKey("2", modifierFlags: [])

        // Assert: on to round 3, round 2 said
        let thirdRound = ear.saying(beginning: "Round 3 of 10: which did you hear?")
        XCTAssertTrue(thirdRound.appears(within: 5))
        XCTAssertTrue(ear.saying(beginning: "Round 2: ").exists)

        // Act: A Dorian chosen in the step
        app.buttons["Choose Scale…"].click()
        let homes = app.sheets.radioGroups.matching(identifier: "Key")
        XCTAssertTrue(homes.firstMatch.appears(within: 5))
        homes.radioButtons["A"].firstMatch.click()
        app.chooseType("Dorian")
        app.sheets.buttons["Choose"].click()

        // Assert: A Dorian's own check, not yet started
        XCTAssertTrue(app.staticTexts["A Dorian"].appears(within: 10))
        XCTAssertTrue(ear.buttons["Start the Ear Check"].appears(within: 5))
        XCTAssertFalse(thirdRound.exists)
    }

    /// A missed check names the note to listen for, with the two scales'
    /// button beside Try Again, and a missed round can be heard again.
    @MainActor
    func testAMissedEarCheckSaysWhatToListenForWithItsButtons() throws {
        // Arrange: G Mixolydian's ear check started
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(on: "G", "Mixolydian")
        let ear = app.groups["Ear check"]
        XCTAssertTrue(ear.buttons["Start the Ear Check"].appears(within: 10))
        ear.buttons["Start the Ear Check"].click()
        XCTAssertTrue(ear.buttons["ear-right-choice"].appears(within: 5))

        // Act: each of the ten rounds answered wrong
        let wrong = ear.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'ear-choice-'")
        ).firstMatch
        for _ in 0..<10 { wrong.click() }

        // Assert
        XCTAssertTrue(
            ear.saying(beginning: "Ear: 0 of 10 right; it needs 9. Listen for F♯ in G major, ")
                .appears(within: 5))
        XCTAssertTrue(ear.buttons["Hear G Major, Then G Mixolydian"].exists)
        XCTAssertTrue(ear.buttons["Try Again"].exists)
        XCTAssertTrue(ear.buttons["Hear That Again"].exists, "the missed round, heard again")
        try app.auditAccessibility()
    }
}

extension XCUIElement {
    /// What inside says, as its label or value, something beginning
    /// `start`: an ear check's round, whose count right varies.
    @MainActor
    fileprivate func saying(beginning start: String) -> XCUIElement {
        descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
        ).firstMatch
    }
}
