import XCTest

/// Theory and Cards: the page, its keys, its lessons, and Space.
final class LearnUITests: UITestCase {
    /// Along the way, the neck's key names its newest sharp, and its chords
    /// switch to sevenths, as a mode's do.
    @MainActor
    func testChoosingAKeyShowsItsChords() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.buttons["D major"].click()

        // Assert: D major's chords, with C♯dim as its seventh, and its
        // I, IV, V, I named by them, under a circle that says what its
        // counts are
        XCTAssertTrue(app.buttons["7: C sharp diminished"].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts["Outside each key: its number of sharps or flats."].exists,
            "the circle's caption")
        XCTAssertTrue(app.buttons["4: G major"].exists)
        XCTAssertTrue(app.buttons["Hear D major, G major, A major, D major"].exists)
        XCTAssertTrue(
            app.buttons["Hear the four-chord loop: D major, A major, B minor, G major"].exists,
            "its I, V, vi, IV, named for what it is")
        XCTAssertTrue(
            app.staticTexts["Click a chord to hear it."].exists, "the tiles said to play")

        // Assert: the circle shades the same seven, each said by what it
        // is to D major, C♯dim beside F♯m; F major isn't one of them
        XCTAssertTrue(
            (app.buttons["A major"].value as? String)?.hasPrefix("the 5 chord of D major")
                ?? false, "A, the V, shaded")
        XCTAssertTrue(
            (app.buttons["B minor, relative of D major"].value as? String)?
                .hasPrefix("the 6 chord of D major") ?? false, "Bm, the vi, shaded")
        XCTAssertTrue(
            app.buttons["C sharp diminished, the 7 chord of D major"].exists,
            "C♯dim, the vii°, innermost, a button that plays it")
        XCTAssertFalse(
            (app.buttons["F major"].value as? String)?.contains("chord of") ?? true,
            "F major, outside the key, not shaded")

        // Assert: the neck's diamond, D major's newest sharp
        let key = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Marks:' OR value BEGINSWITH 'Marks:'")
        ).firstMatch
        XCTAssertTrue(key.appears(within: 5), "the key under the neck")
        let marks = [key.label, key.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(marks.contains("C sharp: the newest sharp"), marks)

        // Act: its chords as sevenths
        app.radioButtons["Sevenths"].click()

        // Assert: the V is A7
        XCTAssertTrue(app.buttons["5: A seven"].appears(within: 5), "D major's V7, A7")
    }

    /// The inner ring's minor key is chosen as itself, not as the major
    /// key outside it.
    @MainActor
    func testChoosingAMinorKeyShowsItsOwnChords() throws {
        // Arrange
        let app = openLearn()
        let eMinor = app.buttons["E minor, relative of G major"]
        XCTAssertTrue(eMinor.appears(within: 5), "Em on the circle's inner ring")

        // Act
        eMinor.click()

        // Assert: E minor, its chords from E, and its i, iv, V7, i
        XCTAssertTrue(app.staticTexts["E minor on the neck"].appears(within: 5), "E minor shown")
        XCTAssertTrue(app.buttons["1: E minor"].exists, "its i chord, Em")
        XCTAssertTrue(app.buttons["flat 3: G major"].exists, "its ♭III, G")
        XCTAssertTrue(
            app.buttons["Hear E minor, A minor, B seven, E minor"].exists, "its i, iv, V7, i")
        XCTAssertTrue(eMinor.isSelected, "Em chosen, not G")
        XCTAssertFalse(app.buttons["G major"].isSelected, "G major not chosen")
    }

    @MainActor
    func testFSharpIsAlsoGFlatAndItsFifthIsCSharp() throws {
        // Arrange
        let app = openLearn()
        let fSharp = app.buttons["F sharp major, also written G flat major"]
        XCTAssertTrue(fSharp.appears(within: 5))

        // Act
        fSharp.click()

        // Assert: a fifth above F♯ is C♯, the same notes as D♭
        let fifth = "C♯ major (the same notes as D♭ major), a fifth above"
        let neighbors = app.staticTexts.matching(
            NSPredicate(format: "value CONTAINS %@ OR label CONTAINS %@", fifth, fifth))
        XCTAssertTrue(neighbors.firstMatch.appears(within: 5))
    }

    @MainActor
    func testTheKeysOtherSpellingIsChosenBesideItsName() throws {
        // Arrange: F♯ major, which the circle writes large
        let app = openLearn()
        let fSharp = app.buttons["F sharp major, also written G flat major"]
        XCTAssertTrue(fSharp.appears(within: 5))
        fSharp.click()

        // Act: a link-style button, a link on some systems
        app.descendants(matching: .any)["Also written G flat major"].firstMatch.click()

        // Assert: G♭ major, its IV written C♭, not B
        XCTAssertTrue(app.buttons["4: C flat major"].appears(within: 5))
        XCTAssertTrue(app.buttons["G flat major, also written F sharp major"].exists)

        // Act: C♭ major, its IV on the circle
        app.buttons["C flat major, also written B major"].click()

        // Assert: the circle writes C♭ major's ii D♭m, where C♯m sits, and
        // VoiceOver names the key that button chooses, its spelling after
        let cSharpMinor = app.buttons["C sharp minor, relative of E major"]
        XCTAssertTrue(cSharpMinor.appears(within: 5), "the key the button chooses")
        XCTAssertTrue(
            (cSharpMinor.value as? String)?.contains("written D flat minor") ?? false,
            "the chord row's spelling in its value")
    }

    /// Along the way, the window is titled for the screen it shows, its
    /// two pickers are named apart for VoiceOver, and lesson 1, chosen as
    /// next, draws its natural notes, which the audit then reads.
    @MainActor
    func testTheLearnPagePassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openLearn()

        // Act & Assert
        XCTAssertTrue(
            app.windows["Theory and Cards"].appears(within: 5), "the window titled Theory and Cards"
        )
        // Assert: the pickers named apart
        let named = { (name: String) in app.descendants(matching: .any)[name].firstMatch }
        XCTAssertTrue(named("Keys or Modes").exists, "the toolbar's picker named Keys or Modes")
        XCTAssertTrue(named("Neck shows").exists, "the neck's picker named Neck shows")
        XCTAssertFalse(named("Show").exists, "no picker named only Show")
        // Assert: lesson 1's neck
        let naturals = "Fretboard: the natural notes, frets 0 to 12"
        XCTAssertTrue(
            app.images.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", naturals, naturals)
            ).firstMatch.exists, "lesson 1's natural notes")
        // Assert: the audit
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "learn"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()
    }

    @MainActor
    func testASongsKeyOpensInTheoryAndCards() throws {
        // Arrange: the long song, guessed to be in A minor
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        // A link, as it goes somewhere.
        let learn = app.links["Learn This Key"]
        XCTAssertTrue(learn.appears(within: 30))

        // Act
        learn.click()

        // Assert: its own key, A minor, chosen on the circle's inner ring,
        // not the C major of its notes
        XCTAssertTrue(app.staticTexts["Theory and Cards"].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts["A minor on the neck"].appears(within: 5), "the song's minor key shown")
        // And the song is listed with its own key, a link back to it
        XCTAssertTrue(
            app.staticTexts["Your songs that use A minor’s notes"].appears(within: 5),
            "the song listed under its key")
        XCTAssertTrue(
            app.staticTexts[
                "Over any of these, your minor pentatonic box 1 fits at fret 5: A minor pentatonic."
            ].exists, "the box that fits over the key's songs")
        app.links["Song Long (A minor)"].click()
        XCTAssertTrue(app.links["Learn This Key"].appears(within: 30))
    }

    /// The top of the page names the next lesson, past the fold, and
    /// Show Lesson opens it; marked done, the next one along is named.
    @MainActor
    func testALessonMarkedDoneMovesNextAlong() throws {
        // Arrange: lesson 2 chosen, ahead of the path
        let app = openLearn()
        let first = app.buttons["1. Notes and half steps"]
        let second = app.buttons["2. The major scale’s steps"]
        XCTAssertTrue(first.appears(within: 5))
        XCTAssertEqual(first.value as? String, "Next")
        second.click()
        let firstsText = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Each fret is a half step",
                "Each fret is a half step")
        ).firstMatch
        XCTAssertTrue(firstsText.disappears(within: 5))
        let named = { (line: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", line, line)
            ).firstMatch
        }

        // Act: Show Lesson, at the top of the page
        app.buttons["Show Lesson"].click()

        // Assert: the next lesson, lesson 1, chosen
        XCTAssertTrue(firstsText.appears(within: 5))

        // Act: marked done
        app.checkBoxes["Lesson done"].click()

        // Assert: done, and lesson 2 next, named at the top
        XCTAssertEqual(first.value as? String, "Done")
        XCTAssertEqual(second.value as? String, "Next")
        XCTAssertTrue(
            named("Next lesson: The major scale’s steps (Keys, lesson 2)").appears(within: 5))
        try app.auditAccessibility()
    }

    /// Along the way, the relative minor's lesson has its button too, and
    /// the chapter ends on finding a song's key.
    @MainActor
    func testTheIntervalsLessonHasItsSoundOnTheKeysPage() throws {
        // Arrange: lesson 1 chosen, which has no sound
        let app = openLearn()
        let lesson = app.buttons["3. Intervals by sound and fret"]
        XCTAssertTrue(lesson.appears(within: 5))

        // Act
        lesson.click()

        // Assert: lesson 3's button, which plucks its intervals
        XCTAssertTrue(
            app.buttons["Hear a Fifth, Then a Major Third"].appears(within: 5),
            "lesson 3's button")
        try app.auditAccessibility()

        // Act: the relative minor's lesson, scrolled into sight first
        let relativeMinor = app.buttons["6. Every major key has a relative minor"]
        ColdRunUITests.scroll(app.scrollViews["Detail"], toShow: relativeMinor)
        relativeMinor.click()

        // Assert: its button, the same notes over G, then over E
        XCTAssertTrue(
            app.buttons["Hear G Major’s Notes over G, Then over E"].appears(within: 5),
            "the relative minor lesson's button")

        // Act: the chapter's last lesson, scrolled into sight first
        let songsKey = app.buttons["9. Find a song’s key"]
        ColdRunUITests.scroll(app.scrollViews["Detail"], toShow: songsKey)
        songsKey.click()

        // Assert: its task, on the person's own songs
        let rests = "the chord it rests on"
        let task = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", rests, rests)
        ).firstMatch
        XCTAssertTrue(task.appears(within: 5), "the lesson that finds a song's key")

        // Act: Today, then back to the page
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(task.disappears(within: 5), "the page left")
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()

        // Assert: lesson 9 still chosen, not the path's next
        XCTAssertTrue(task.appears(within: 5), "the lesson chosen kept")
        XCTAssertTrue(songsKey.isSelected, "lesson 9's row chosen")
    }

    @MainActor
    func testTheViewChosenComesBackAfterARelaunch() throws {
        // Arrange: Modes chosen on the page's switch
        let app = openLearn()
        let gMajorsModes = app.buttons["A Dorian, which shares its notes with G major"]
        app.radioButtons["Modes"].click()
        XCTAssertTrue(gMajorsModes.appears(within: 5))

        // Act: quit, open again, and go back to the page
        app.relaunch()
        let page = app.outlines["Songs"].staticTexts["Theory and Cards"]
        XCTAssertTrue(page.appears(within: 10))
        page.click()

        // Assert: Modes, though the next lesson is in the Keys chapter
        XCTAssertTrue(gMajorsModes.appears(within: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)
    }

    @MainActor
    func testShowItsModesComesBackAfterARelaunch() throws {
        // Arrange: Modes shown from the key's button, not the switch
        let app = openLearn()
        let showItsModes = app.buttons["Show Its Modes"]
        XCTAssertTrue(showItsModes.appears(within: 5))
        showItsModes.click()
        let gMajorsModes = app.buttons["A Dorian, which shares its notes with G major"]
        XCTAssertTrue(gMajorsModes.appears(within: 5))

        // Act: quit, open again, and go back to the page
        app.relaunch()
        let page = app.outlines["Songs"].staticTexts["Theory and Cards"]
        XCTAssertTrue(page.appears(within: 10))
        page.click()

        // Assert: Modes, as the person left it
        XCTAssertTrue(gMajorsModes.appears(within: 5))
        XCTAssertEqual(app.radioButtons["Modes"].value as? Int, 1)
    }

    @MainActor
    func testSpacePlaysAndStopsAModesBackingChords() throws {
        // Arrange: G major's modes, the sidebar still holding the keys
        let app = openLearn()
        app.radioButtons["Modes"].click()
        let chords = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH %@", "Backing chords:")
        ).firstMatch
        XCTAssertTrue(chords.appears(within: 5))
        XCTAssertEqual(chords.value as? Int, 0)

        // Act: Space
        app.typeKey(" ", modifierFlags: [])

        // Assert: the chords play, their checkbox on
        XCTAssertTrue(chords.satisfies(within: 5) { $0.value as? Int == 1 })

        // Act: a darker mode on the row, which takes the keys and plays
        // on; then Space
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "G Mixolydian,"))
            .firstMatch.click()
        app.typeKey(" ", modifierFlags: [])

        // Assert: they stop
        XCTAssertTrue(chords.satisfies(within: 5) { $0.value as? Int == 0 })
    }
}
