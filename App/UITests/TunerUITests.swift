import XCTest

final class TunerUITests: UITestCase {
    @MainActor
    private func openTuner() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey("t", modifierFlags: [.command, .shift])
        XCTAssertTrue(app.windows["Tuner"].appears(within: 10))
        return app
    }

    @MainActor
    func testTheTunerHearsAnASharpAndSaysToComeUpToTheNote() throws {
        // Act: the test input plays the A string 8 cents sharp
        let app = openTuner()

        // Assert: what to do, in plain words with no cents
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.staticTexts["5th string, A"].appears(within: 10))
        XCTAssertTrue(
            tuner.staticTexts["Sharp: loosen it a little below A, then tighten up to it"]
                .appears(within: 5))
        let cents = tuner.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] 'cents' OR value CONTAINS[c] 'cents'"))
        XCTAssertEqual(cents.count, 0)
    }

    /// A string chosen is measured from until Auto, or until another
    /// tuning is chosen from the list, which goes back to Auto and names
    /// its strings: two that share a note apart, and in flats where the
    /// tuning has them.
    ///
    /// The only check that the string buttons, Auto and the list of
    /// tunings reach the tuner (`TunerModel.pick`, `chooseAuto` and
    /// `tuning`); TuningTargetTests pins the rules.
    @MainActor
    func testAStringIsTunedUntilAutoOrAnotherTuning() throws {
        // Arrange: the test input plays the A string
        let app = openTuner()
        let tuner = app.windows["Tuner"]
        let auto = tuner.buttons["Auto"]
        let lowE = tuner.buttons["6th string, E"]
        XCTAssertTrue(auto.appears(within: 5))
        XCTAssertTrue(auto.isSelected, "Auto is chosen at first")

        // Act: choose the low E string
        lowE.click()

        // Assert: chosen, and the A heard is measured from E
        XCTAssertTrue(lowE.satisfies(within: 5) { $0.isSelected })
        XCTAssertFalse(auto.isSelected)
        XCTAssertTrue(
            tuner.staticTexts["This is A: loosen it down to E"].appears(within: 5))

        // Act: back to Auto
        auto.click()

        // Assert: the A string found again
        XCTAssertTrue(auto.satisfies(within: 5) { $0.isSelected })
        XCTAssertFalse(lowE.isSelected)
        XCTAssertTrue(
            tuner.staticTexts["Sharp: loosen it a little below A, then tighten up to it"]
                .appears(within: 5))

        // Act: the low E string again, then, once its line has settled
        // above the tunings, Drop D, whose 6th and 4th strings are both D
        lowE.click()
        XCTAssertTrue(lowE.satisfies(within: 5) { $0.isSelected })
        XCTAssertTrue(
            tuner.staticTexts["This is A: loosen it down to E"].appears(within: 5),
            "the low E chosen again")
        tuner.buttons["Tuning: Standard"].click()
        let dropD = app.popovers.radioButtons["Drop D"]
        XCTAssertTrue(dropD.appears(within: 5))
        dropD.click()

        // Assert: Auto again, and each D said apart by its string
        XCTAssertTrue(tuner.buttons["Tuning: Drop D"].appears(within: 5))
        XCTAssertTrue(auto.isSelected)
        XCTAssertTrue(tuner.buttons["6th string, D"].exists)
        XCTAssertTrue(tuner.buttons["4th string, D"].exists)
        XCTAssertTrue(tuner.buttons["1st string, high E"].exists)

        // Act: open the list, and choose E♭ standard
        tuner.buttons["Tuning: Drop D"].click()
        let eFlat = app.popovers.radioButtons["E♭ standard (half step down)"]
        let listed = eFlat.appears(within: 5)
        eFlat.click()

        // Assert: one click chose it from the ten and closed the list, its
        // strings in flats
        XCTAssertTrue(listed, "the tunings are listed")
        XCTAssertTrue(
            tuner.buttons["Tuning: E♭ standard (half step down)"].appears(within: 5))
        XCTAssertTrue(eFlat.disappears(within: 5))
        XCTAssertTrue(tuner.buttons["2nd string, B♭"].exists)
        XCTAssertTrue(tuner.buttons["1st string, high E♭"].exists)
    }

    /// Through the Mac's microphone and speakers, a string clicked is
    /// waited out while its note rings: the reading clears at once, the
    /// advice names the tuner's note, nothing is read while it rings, and
    /// the guitar is read again once it ends.
    ///
    /// The only check that a click reaches the waiting (`TunerModel.pick`,
    /// its clear and `show`'s mask) and that the advice says it;
    /// OwnReferenceTests pins the rule.
    @MainActor
    func testAStringClickedIsWaitedOutWhereTheMicrophoneHearsIt() throws {
        // Arrange: the test input plays the A string; the reference, silent,
        // is heard for four seconds from each click
        var library = FixtureLibrary(songs: ["Song A"])
        library.tunerHearsItsReference = true
        let app = library.launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey("t", modifierFlags: [.command, .shift])
        let tuner = app.windows["Tuner"]
        let guitarRead =
            tuner.staticTexts["Sharp: loosen it a little below A, then tighten up to it"]
        XCTAssertTrue(guitarRead.appears(within: 10), "the A string read")

        // Act: click the A string
        tuner.buttons["5th string, A"].click()
        let clicked = ContinuousClock.now

        // Assert: at once, the A string's reading gone and the note named
        XCTAssertTrue(tuner.staticTexts["No note"].exists, "the reading cleared at once")
        XCTAssertTrue(
            tuner.staticTexts["Listening again when the tuner's A ends"].exists,
            "the advice names the tuner's note at once")

        // Assert: nothing read while it rings, then the guitar again
        XCTAssertTrue(guitarRead.staysAway(for: 2, since: clicked), "nothing read while it rings")
        XCTAssertTrue(guitarRead.appears(within: 6), "the guitar read once it ends")
    }

    /// Audits the tuner, then again with its list of tunings open: a
    /// popover, which the audit reaches only while it shows.
    @MainActor
    func testTheTunerPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openTuner()
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.staticTexts["5th string, A"].appears(within: 10))

        // Act & Assert: the tuner
        try app.auditAccessibility()

        // Act: open the list of tunings
        tuner.buttons["Tuning: Standard"].click()

        // Assert: listed, and audited open
        XCTAssertTrue(
            app.popovers.radioButtons["Drop D"].appears(within: 5), "the tunings are listed")
        try app.auditAccessibility()
    }

    /// The guitar's input, chosen where the tuner hears it, is the one
    /// Play's amp shows and Settings keeps: one setting, three places.
    /// Along the way, the Tuner with the choice passes the audit.
    @MainActor
    func testTheGuitarsInputChosenOnTheTunerIsPlaysToo() throws {
        // Arrange: an interface with two inputs, the Tuner open
        var library = FixtureLibrary(songs: ["Song A"])
        library.inputHasTwo = true
        let app = library.launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey("t", modifierFlags: [.command, .shift])
        let tuner = app.windows["Tuner"]
        let stereo = tuner.radioButtons["Stereo Pedal"]
        XCTAssertTrue(stereo.appears(within: 10), "the Tuner offers the guitar's input")
        XCTAssertEqual(
            tuner.radioButtons["Input 1"].value as? Int, 1,
            "input 1 at first")

        // Act: the stereo pedal's two inputs chosen on the Tuner
        stereo.click()

        // Assert: chosen, and audited
        XCTAssertTrue(stereo.satisfies(within: 5) { $0.value as? Int == 1 }, "chosen")
        try app.auditAccessibility()

        // Act: Play, in the main window
        tuner.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()

        // Assert: Play's amp hears the same input
        let onPlay = app.radioButtons["Stereo Pedal"]
        XCTAssertTrue(onPlay.appears(within: 5), "Play shows the guitar's input")
        XCTAssertEqual(onPlay.value as? Int, 1, "the input chosen on the Tuner")
    }

    /// A tuner that hears nothing, on an interface with two inputs, says
    /// which it listens on, so a guitar in the other points to the choice
    /// under it.
    @MainActor
    func testATunerHearingNothingSaysWhichInputItListensOn() throws {
        // Arrange: two inputs, nothing heard, the Tuner open
        var library = FixtureLibrary(songs: ["Song A"])
        library.inputHasTwo = true
        library.tunerHears = .nothing
        let app = library.launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey("t", modifierFlags: [.command, .shift])
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(
            tuner.staticTexts["Play one string. Listening on Input 1."].appears(within: 10),
            "says input 1, the one chosen")

        // Act: input 2 chosen
        tuner.radioButtons["Input 2"].click()

        // Assert
        XCTAssertTrue(
            tuner.staticTexts["Play one string. Listening on Input 2."].appears(within: 5),
            "says input 2")
    }

    @MainActor
    func testASessionsTuneStepCanUseYourOwnTuner() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["10 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["I'll Use My Own Tuner"].appears(within: 10))

        // Act
        app.buttons["I'll Use My Own Tuner"].click()

        // Assert: on to the next step
        XCTAssertTrue(app.staticTexts["Hear it first"].appears(within: 5))
    }
}
