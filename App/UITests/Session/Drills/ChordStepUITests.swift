import XCTest

/// The chord changes step's key and the chords outside it: found chords
/// suggested with the key heard, the key chosen, the borrowed chord said
/// and why it fits, and the song's Key shift followed.
final class ChordStepUITests: UITestCase {
    @MainActor
    func testFoundChordsAreSuggestedWithTheKeyToConfirmOrChange() throws {
        // Arrange: a song whose chords were found, G D C F three times
        // ending on G, in a session
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.startSession("15 min", song: "Song Chorded", drills: ["Chord changes"])

        // Act: on to its chord changes step, after the cold run
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: the key guessed, the loop found, and F, outside G major,
        // to check by ear
        XCTAssertTrue(app.staticTexts["Key: G major (probably)"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["Found in the song: G D C F"].exists)
        let checkByEar =
            "F isn't in G major. Songs often use chords outside their key, but finding chords can go wrong"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", checkByEar, checkByEar)
            ).firstMatch.exists)
        XCTAssertTrue(app.buttons["Hear C to F"].exists)
        try app.auditAccessibility()

        // Act: take them as the song's chords
        app.buttons["Use These Chords"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Chords: G D C F"].appears(within: 5))

        // Act: change the key to G major
        app.buttons["Change Key…"].click()

        // Assert: the chooser, which passes the audit
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.appears(within: 5))
        try app.auditAccessibility()

        // Act
        chooseKey(in: app, mode: "Major")

        // Assert: chosen, so no longer a guess, and the F the song keeps
        // named under its chords with what to play while it sounds
        XCTAssertTrue(app.staticTexts["Key: G major"].appears(within: 5))
        XCTAssertFalse(app.buttons["Confirm Key"].exists)
        XCTAssertTrue(
            text(
                in: app, written: "F isn't in G major. Songs do this often: play it as written.",
                spoken: "F major isn't in G major. Songs do this often: play it as written."
            ).exists)
        XCTAssertTrue(borrowedF(in: app).exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testWhyABorrowedChordFitsOpensUnderItAndClosesAgain() throws {
        // Arrange: G D C F in G major, F borrowed
        let app = chordsInGMajor()
        let reason = text(
            in: app,
            beginning: "♭VII is built on F, a fret below F♯, the 7th note of the G major scale.",
            spoken: "flat 7 is built on F, a fret below F sharp,")

        // Act: ask why F fits
        app.buttons["Why F major fits"].click()

        // Assert: what its numeral counts and where it comes from
        XCTAssertTrue(reason.appears(within: 5))
        try app.auditAccessibility()

        // Act: hide it
        app.buttons["Why F major fits"].click()

        // Assert: hidden again
        XCTAssertFalse(reason.exists)

        // Act: open it again, then make it G Mixolydian, the F being its own
        app.buttons["Why F major fits"].click()
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Mixolydian")

        // Assert
        XCTAssertTrue(app.staticTexts["Key: G Mixolydian"].appears(within: 5))
        XCTAssertFalse(borrowedF(in: app).exists)

        // Act: back to G major
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Major")

        // Assert: F borrowed again, its reason shut until asked for
        XCTAssertTrue(borrowedF(in: app).appears(within: 5))
        XCTAssertFalse(reason.exists, "opened by itself")
    }

    /// Song Chorded's chord changes step, its found chords G D C F taken as
    /// its chords and its key chosen as G major.
    @MainActor
    private func chordsInGMajor() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.startSession("15 min", song: "Song Chorded", drills: ["Chord changes"])
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Use These Chords"].appears(within: 5))
        app.buttons["Use These Chords"].click()
        XCTAssertTrue(app.staticTexts["Chords: G D C F"].appears(within: 5))
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Major")
        XCTAssertTrue(app.staticTexts["Key: G major"].appears(within: 5))
        return app
    }

    /// The line naming F as borrowed in G major, with what to play while
    /// it sounds.
    @MainActor
    private func borrowedF(in app: XCUIApplication) -> XCUIElement {
        text(
            in: app,
            written:
                "F (♭VII) is borrowed. While F plays, play the note F in place of F♯, a fret lower.",
            spoken:
                "F major (flat 7) is borrowed. While F major plays, play the note F in place of F sharp, a fret lower."
        )
    }

    /// A text that begins with `written`, or with `spoken` as VoiceOver
    /// says it, in its label or its value: which macOS fills differs from
    /// one release to the next (CI's put the spoken words in the value).
    @MainActor
    private func text(
        in app: XCUIApplication, beginning written: String, spoken: String
    )
        -> XCUIElement
    {
        app.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH %@ OR value BEGINSWITH %@ OR label BEGINSWITH %@ OR value BEGINSWITH %@",
                written, written, spoken, spoken)
        ).firstMatch
    }

    /// A text showing `written`, or saying `spoken` to VoiceOver, which
    /// macOS reports as its label or its value.
    @MainActor
    private func text(in app: XCUIApplication, written: String, spoken: String) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(
                format: "label IN %@ OR value IN %@", [written, spoken], [written, spoken])
        ).firstMatch
    }

    /// Chooses G and `mode` in the open key chooser, and uses them.
    @MainActor
    private func chooseKey(in app: XCUIApplication, mode: String) {
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.appears(within: 5))
        chooser.radioButtons["G"].click()
        chooser.radioGroups["Mode"].radioButtons
            .matching(NSPredicate(format: "label BEGINSWITH %@", mode)).firstMatch.click()
        chooser.buttons["Use This Key"].click()
    }

    /// The step comes before the song's, where its sections are named;
    /// back on it, the chords outside the key say where they sound by the
    /// names given there.
    @MainActor
    func testAChorusRenamedInTheSongStepIsNamedBackInTheChords() throws {
        // Arrange: G D C F, F only in the chorus, taken in G major; then
        // on to the song's step
        let song = "Song Long Parts Chorded"
        let app = FixtureLibrary(songs: [song]).launch()
        app.startSession("15 min", song: song, drills: ["Chord changes"])
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Use These Chords"].appears(within: 5))
        app.buttons["Use These Chords"].click()
        app.buttons["Change Key…"].click()
        chooseKey(in: app, mode: "Major")
        let borrowed = { (place: String) in
            self.text(
                in: app, beginning: "\(place) borrows F (♭VII)",
                spoken: "\(place) borrows F major (flat 7)")
        }
        XCTAssertTrue(borrowed("The chorus").appears(within: 5))
        app.typeKey(.rightArrow, modifierFlags: .command)
        let chorus = app.buttons.matching(NSPredicate.text(beginning: "Chorus, ")).firstMatch
        XCTAssertTrue(chorus.appears(within: 10), "the chorus's band in the player")

        // Act: the chorus renamed in the song's player, then back. Near
        // its start, and once its own buttons show, as ReviewSteps'
        // renameTheVerse: a click as they appear can miss.
        chorus.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).click()
        let section = app.groups["Section"]
        XCTAssertTrue(
            section.staticTexts.matching(NSPredicate.text(beginning: "Chorus")).firstMatch
                .appears(within: 5), "the chorus chosen")
        section.buttons["Rename…"].click()
        let name = app.sheets.textFields.firstMatch
        XCTAssertTrue(name.appears(within: 5))
        name.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("Big Chorus")
        app.sheets.buttons["Save"].click()
        app.typeKey(.leftArrow, modifierFlags: .command)

        // Assert: F said to sound in the chorus as it is named now
        XCTAssertTrue(borrowed("The big chorus").appears(within: 5))
    }

    @MainActor
    func testTheChordsFollowTheSongsKeyShift() throws {
        // Arrange: G D C F found in a G major song saved up 2 frets, in a
        // session
        let app = FixtureLibrary(songs: ["Song Shifted Chorded"]).launch()
        app.startSession("15 min", song: "Song Shifted Chorded", drills: ["Chord changes"])

        // Act: on to its chord changes step, after the cold run
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: found and keyed as heard, two frets up
        XCTAssertTrue(
            app.staticTexts["Key: A major (probably), with the song moved up 2 frets"]
                .appears(within: 5))
        XCTAssertTrue(app.staticTexts["Found in the song: A E D G"].exists)

        // Act: take them as the song's chords
        app.buttons["Use These Chords"].click()

        // Assert: the drill's chords are the ones heard
        XCTAssertTrue(app.staticTexts["Chords: A E D G"].appears(within: 5))
    }

    @MainActor
    func testTheKeyChooserStillWorksWhileTheSessionIsPaused() throws {
        // Arrange: the key chooser open on the song's chord changes
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.startSession("15 min", song: "Song Chorded", drills: ["Chord changes"])
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.staticTexts["Key: G major (probably)"].appears(within: 5))
        app.buttons["Change Key…"].click()
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.appears(within: 5))

        // Act: the session pauses, as it does when the Mac sleeps; then E,
        // across the rows from G
        app.typeKey("p", modifierFlags: [.option, .command])
        XCTAssertTrue(app.buttons["Resume Session"].appears(within: 5))
        chooser.radioButtons["E"].click()
        chooser.buttons["Use This Key"].click()

        // Assert: chosen, and the session still paused
        XCTAssertTrue(app.staticTexts["Key: E major"].appears(within: 5))
        XCTAssertTrue(app.buttons["Resume Session"].exists)
    }
}
