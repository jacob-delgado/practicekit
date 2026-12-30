import XCTest

/// The song's chords in time, above the waveform.
final class ChordsUITests: UITestCase {
    @MainActor
    private func openChords() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("c", modifierFlags: [.command, .control])
        XCTAssertTrue(app.buttons["Find Chords"].appears(within: 5))
        return app
    }

    /// Names the chord in the open sheet and saves it with Return once Save
    /// is enabled. Typed in one go, a busy runner can deliver the Return
    /// before the field has passed the name on, and Save, still disabled,
    /// ignores it.
    @MainActor
    private func name(_ symbol: String, in app: XCUIApplication) {
        app.typeText(symbol)
        XCTAssertTrue(
            app.sheets.buttons["Save"].satisfies(within: 10) { $0.isEnabled })
        app.typeKey(.return, modifierFlags: [])
    }

    /// The chord blocks in the lane.
    @MainActor
    private func blocks(_ app: XCUIApplication) -> XCUIElementQuery {
        app.groups["Chords"].buttons
    }

    @MainActor
    func testFindChordsMakesADraftAndPassesTheAudit() throws {
        // Arrange
        let app = openChords()

        // Act
        app.buttons["Find Chords"].click()

        // Assert: a draft, which finding again replaces without asking
        XCTAssertTrue(app.buttons["Find Chords Again"].appears(within: 20))
        XCTAssertGreaterThan(blocks(app).count, 0)
        try app.auditAccessibility()
    }

    @MainActor
    func testTheLaneSaysTheNextChordAndTheBeatsToIt() throws {
        // Act: a song whose chords were found, G then D two seconds in,
        // its drums on every half second
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.outlines["Songs"].staticTexts["Song Chorded"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("c", modifierFlags: [.command, .control])

        // Assert: D, counted down in the drums' beats
        let next = NSPredicate(
            format: "label == 'Next chord' AND value MATCHES 'D in [0-9]+ beats'")
        XCTAssertTrue(app.staticTexts.matching(next).firstMatch.appears(within: 10))
        XCTAssertEqual(app.staticTexts["Chord now"].value as? String, "G")
    }

    /// Also: Edit › Undo Add Chord on a song that had none leaves none,
    /// said as before, with nothing for Find Chords to ask about
    /// (`ChordTimelineTests.aChordAddedThenUndoneLeavesNoOnesWork`).
    @MainActor
    func testAChordAddedByKeyStartsAtThePlayPosition() throws {
        // Arrange
        let app = openChords()

        // Act
        app.typeKey("k", modifierFlags: [.command, .control])
        XCTAssertTrue(app.staticTexts["Add a Chord at 0:00"].appears(within: 5))
        name("Am7", in: app)

        // Assert
        let chord = blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'Am7,'")).firstMatch
        XCTAssertTrue(chord.appears(within: 5))
        XCTAssertEqual(app.staticTexts["Chord now"].value as? String, "Am7")

        // Act: Edit › Undo Add Chord
        app.typeKey("z", modifierFlags: .command)

        // Assert: no chords, as before
        XCTAssertTrue(
            app.staticTexts[
                "No chords yet: find a first draft from the sound, or add them as the song plays."
            ].appears(within: 5), "the lane says there are none")
        XCTAssertTrue(app.buttons["Find Chords"].exists, "Find Chords has nothing to ask about")
    }

    @MainActor
    func testChordsAreNamedAsHeardWithTheKeyShifted() throws {
        // Arrange: the song up 2, and a chord named as it's heard there
        let app = openChords()
        app.buttons["Raise Key"].click()
        app.buttons["Raise Key"].click()
        app.typeKey("k", modifierFlags: [.command, .control])
        XCTAssertTrue(app.staticTexts["Add a Chord at 0:00"].appears(within: 5))
        name("Bm7", in: app)
        XCTAssertTrue(
            blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'Bm7,'")).firstMatch
                .appears(within: 5))

        // Act
        app.buttons["Lower Key"].click()
        app.buttons["Lower Key"].click()

        // Assert: back in the recording's key, it's the chord recorded
        let recorded = blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'Am7,'"))
            .firstMatch
        XCTAssertTrue(recorded.appears(within: 5))
        XCTAssertEqual(app.staticTexts["Chord now"].value as? String, "Am7")
    }

    @MainActor
    func testBehindTheGuitarsCapoChordsAreNamedByTheirShapes() throws {
        // Arrange: a chord heard as A, and the Tuning and Capo sheet open
        let app = openChords()
        app.typeKey("k", modifierFlags: [.command, .control])
        XCTAssertTrue(app.staticTexts["Add a Chord at 0:00"].appears(within: 5))
        name("A", in: app)
        XCTAssertTrue(
            blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'A,'")).firstMatch
                .appears(within: 5))
        app.buttons["Tuning and capo: Standard"].click()
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10))

        // Act: a capo on the guitar's fret 2
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Done"].click()

        // Assert: the A is played as a G shape behind it, and still said
        // as the A it sounds
        let shape = blocks(app).matching(
            NSPredicate(format: "label BEGINSWITH 'G (sounds A),'")
        ).firstMatch
        XCTAssertTrue(shape.appears(within: 5))
        XCTAssertTrue(app.staticTexts["Shapes for capo 2"].exists)
        XCTAssertEqual(app.staticTexts["Chord now"].value as? String, "G (sounds A)")
    }

    @MainActor
    func testAChordCanBeRenamedFromItsMenu() throws {
        // Arrange
        let app = openChords()
        app.typeKey("k", modifierFlags: [.command, .control])
        name("Am7", in: app)
        let chord = blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'Am7,'")).firstMatch
        XCTAssertTrue(chord.appears(within: 5))

        // Act
        chord.rightClick()
        app.menuItems["Rename Am7…"].click()
        app.typeKey("a", modifierFlags: .command)
        name("G", in: app)

        // Assert
        XCTAssertTrue(
            blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'G,'")).firstMatch
                .appears(within: 5))
    }

    /// Without its context menu, which a novice doesn't think to open.
    @MainActor
    func testTheChordNowCanBeRenamedAndRemovedBesideIt() throws {
        // Arrange
        let app = openChords()
        app.typeKey("k", modifierFlags: [.command, .control])
        name("Am7", in: app)
        XCTAssertTrue(app.buttons["Rename Am7…"].appears(within: 5))

        // Act: rename it, then remove it
        app.buttons["Rename Am7…"].click()
        app.typeKey("a", modifierFlags: .command)
        name("G", in: app)
        let renamed = app.buttons["Remove G"].appears(within: 5)
        app.buttons["Remove G"].click()

        // Assert
        XCTAssertTrue(renamed)
        let chord = blocks(app).matching(NSPredicate(format: "label BEGINSWITH 'G,'")).firstMatch
        XCTAssertTrue(chord.disappears(within: 5))

        // Act: Edit › Undo
        app.typeKey("z", modifierFlags: .command)

        // Assert: back
        XCTAssertTrue(chord.appears(within: 5))
    }

    /// A new draft replaces the chords added by hand, as the question
    /// asked says Edit › Undo can take back. Undo steps back through a
    /// chord added to the draft, then Undo Find Chords puts the chords
    /// added by hand back, and Redo the draft. (The restore is pinned in
    /// the package by `ChordsUndoTests`, an edit's undo by
    /// `ChordTimelineTests`, the found draft an edit's undo brings back by
    /// `ChordCorrectionUndoTests`.)
    @MainActor
    func testUndoOfFindingChordsPutsTheChordsAddedBack() throws {
        // Arrange: a chord added by hand
        let app = openChords()
        app.typeKey("k", modifierFlags: [.command, .control])
        name("D", in: app)
        XCTAssertTrue(app.buttons["Remove D"].appears(within: 5), "the chord added shows")

        // Act: find the chords, replacing those added
        app.buttons["Find Chords…"].click()
        let replace = app.staticTexts["Replace the chords you added?"]
        XCTAssertTrue(replace.appears(within: 5), "Find Chords asks first")
        XCTAssertTrue(
            app.staticTexts[
                "A first draft from the sound replaces the chords you added by hand. "
                    + "While this song is open, Edit\u{00A0}›\u{00A0}Undo brings them back."
            ].exists, "the question says Undo brings them back")
        app.buttons["Replace Chords"].firstMatch.click()

        // Assert: a new draft
        XCTAssertTrue(
            app.buttons["Find Chords Again"].appears(within: 20), "a new draft, uncorrected")

        // Act: a chord added to the draft
        app.typeKey("k", modifierFlags: [.command, .control])
        name("Am7", in: app)

        // Assert
        let added = app.buttons["Remove Am7"]
        XCTAssertTrue(added.appears(within: 5), "the chord added to the draft shows")

        // Act: Edit › Undo Add Chord
        app.typeKey("z", modifierFlags: .command)

        // Assert: the draft as found, which finding again replaces
        // without asking
        XCTAssertTrue(added.disappears(within: 5), "Undo takes the chord added out")
        XCTAssertTrue(
            app.buttons["Find Chords Again"].appears(within: 5), "the draft is back, as found")

        // Act: Edit › Undo Find Chords
        app.typeKey("z", modifierFlags: .command)

        // Assert: the chords added are back, as added
        XCTAssertTrue(app.buttons["Find Chords…"].appears(within: 5), "Undo puts them back")
        XCTAssertTrue(app.buttons["Remove D"].exists, "the chord added is back")

        // Act: Edit › Redo
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Assert: the draft is back, as found, as it was when undone
        XCTAssertTrue(
            app.buttons["Find Chords Again"].appears(within: 5), "Redo puts the draft back")
    }

    /// Chords typed in by hand, never found: Find Chords names them as
    /// added, not corrected.
    @MainActor
    func testFindingChordsAsksBeforeReplacingChordsAdded() throws {
        // Arrange: a chord added by hand
        let app = openChords()
        app.typeKey("k", modifierFlags: [.command, .control])
        name("D", in: app)
        XCTAssertTrue(app.buttons["Find Chords…"].appears(within: 5))

        // Act
        app.buttons["Find Chords…"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Replace the chords you added?"].appears(within: 5))
        XCTAssertTrue(app.buttons["Replace Chords"].exists)
    }

    @MainActor
    func testFindingAgainAsksBeforeReplacingCorrections() throws {
        // Arrange: a draft found, then a chord added to it
        let app = openChords()
        app.buttons["Find Chords"].click()
        XCTAssertTrue(app.buttons["Find Chords Again"].appears(within: 20))
        app.typeKey("k", modifierFlags: [.command, .control])
        name("D", in: app)
        XCTAssertTrue(app.buttons["Find Chords Again…"].appears(within: 5))

        // Act
        app.buttons["Find Chords Again…"].click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["Replace your corrected chords?"].appears(within: 5))
    }
}
