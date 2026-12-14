import XCTest

/// The cold run's set-up is for the run only: the person's saved mix
/// stays as it was, Key comes back after the run, and a mix that leaves
/// part of the band out says what the run needs (docs/design.md, *The
/// method*). The helpers are ``ColdRunUITests``'.
final class ColdRunSetUpUITests: UITestCase {
    /// The run's band is heard for this run only: a mix saved with the
    /// vocals muted and the bass soloed stays so through the cold run,
    /// and the coach says what the run changed.
    @MainActor
    func testTheColdRunsSetUpLeavesTheSavedMixAsItWas() throws {
        // Arrange: Song 120, held at full speed yesterday, kept with its
        // vocals muted and its bass soloed
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song open")
        ColdRunUITests.showMixer(in: app)
        app.switches["Mute Vocals"].click()
        app.switches["Solo Bass"].click()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Act: its cold run, set up as the step begins, then played
        app.startSession(song: "Song 120")
        let changed = ColdRunUITests.setUpLine + " For this run only: vocals on, no part soloed."
        let said = ColdRunUITests.text(changed, in: app).appears(within: 10)
        app.buttons["Clean"].click()

        // Assert: what the run changed, said; the saved mix as it was
        XCTAssertTrue(said, "what the run changed, said")
        ColdRunUITests.showMixer(in: app)
        XCTAssertEqual(app.switches["Mute Vocals"].value as? Int, 1, "the vocals still muted")
        XCTAssertEqual(app.switches["Solo Bass"].value as? Int, 1, "the bass still soloed")
    }

    /// Key comes back after the cold run on a player opened again: the
    /// session keeps where it was, not the step's player.
    @MainActor
    func testKeyComesBackAfterTheColdRunOnAPlayerOpenedAgain() throws {
        // Arrange: Song 120 kept with Key up 1 fret, held at full speed
        // yesterday, its cold run set up; then over to Play and back,
        // which closes the step's player and opens another
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        let raise = app.buttons["Raise Key"]
        XCTAssertTrue(raise.appears(within: 10), "the song open")
        raise.click()
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).appears(within: 5), "Key up 1 fret")
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 10), "set up")
        XCTAssertFalse(ColdRunUITests.keyUpOneFret(in: app).exists, "Key at the song's own")
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10), "back on the cold run")

        // Act
        app.buttons["Clean"].click()

        // Assert
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).appears(within: 5), "Key back up 1 fret")
    }

    /// Only the drums soloed leaves the band out with the guitar: the run
    /// can't count, and the coach says that, not that the guitar is back.
    @MainActor
    func testADrumsSoloAfterTheSetUpSaysTheBandMustBeHeard() throws {
        // Arrange: Song 120's cold run set up
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 10), "set up")

        // Act: the drums soloed
        ColdRunUITests.showMixer(in: app)
        app.switches["Solo Drums"].click()

        // Assert: the band asked for, not the guitar said to be back
        let band = "Drums, bass and vocals all need to be heard for this run to count."
        XCTAssertTrue(ColdRunUITests.text(band, in: app).appears(within: 5), "the band asked for")
        XCTAssertFalse(
            ColdRunUITests.text(ColdRunUITests.keptOnLine, in: app).exists, "the guitar isn't back")

        // Act: the band brought back
        app.buttons["Bring the Band Back"].click()

        // Assert: set up again, for this run, the drums' solo kept in the mix
        let again = ColdRunUITests.setUpLine + " For this run only: no part soloed."
        XCTAssertTrue(ColdRunUITests.text(again, in: app).appears(within: 5), "set up again")
        XCTAssertEqual(app.switches["Solo Drums"].value as? Int, 1, "the solo kept in the mix")
    }

    /// Clean, Miss and what counts as clean stay in view under every line
    /// the set-up says: pinned under the steps, Key's move back and a run
    /// for the teacher armed no longer push them below the panel's foot.
    /// What to do on losing your place scrolls with the steps, the last of
    /// the cold run's own lines, after its why and before its help, so the
    /// pinned row takes no more of the panel than it must. Along the way,
    /// Clean and Miss keep their place as the cold run is marked, and its
    /// line goes.
    @MainActor
    func testTheMarksStayInViewUnderEveryLineOfTheSetUp() throws {
        // Arrange: a cold run that can count, set up again after Raise
        // Key, so the set-up says where Key was
        let app = ColdRunUITests.setUpForAColdRunThatCanCount()
        app.buttons["Raise Key"].click()
        app.buttons["Set Up for the Cold Run"].click()
        XCTAssertTrue(app.buttons["Set Up for the Cold Run"].disappears(within: 5), "set up again")

        // Act: a run for the teacher armed, scrolled to as a person would
        // where the screen leaves it out of view
        let record = app.checkBoxes["Record this run for your teacher"]
        let steps = app.scrollViews.containing(
            .checkBox, identifier: "Record this run for your teacher"
        ).firstMatch
        ColdRunUITests.scroll(steps, toShow: record)
        record.click()

        // Assert: armed, its line said, and the marks still in view
        XCTAssertTrue(
            ColdRunUITests.text(ColdRunUITests.armedLine, in: app).appears(within: 5), "armed")
        XCTAssertTrue(app.buttons["Clean"].isHittable, "Clean in view")
        XCTAssertTrue(app.buttons["Miss"].isHittable, "Miss in view")
        let cleanMeans = ColdRunUITests.text(beginning: "Clean: right notes", in: app)
        XCTAssertTrue(cleanMeans.isHittable, "what counts as clean, in view")
        XCTAssertLessThanOrEqual(
            cleanMeans.frame.maxY, app.buttons["Clean"].frame.minY,
            "what counts as clean right above the marks it decides")

        // Act: the steps scrolled to their foot
        let lostYourPlace = ColdRunUITests.text(beginning: "Lost your place?", in: app)
        ColdRunUITests.scroll(steps, toShow: lostYourPlace)

        // Assert: what to do on losing your place, the last of the cold
        // run's lines, after its why and before its help, over the marks
        let why = ColdRunUITests.text(beginning: "You've played Long Song 120 clean", in: app)
        XCTAssertGreaterThanOrEqual(
            lostYourPlace.frame.minY, why.frame.maxY, "the line on losing your place after why")
        XCTAssertLessThanOrEqual(
            lostYourPlace.frame.maxY, app.buttons["I'm Stuck"].frame.minY,
            "the line on losing your place before the help")
        XCTAssertLessThanOrEqual(
            lostYourPlace.frame.maxY, cleanMeans.frame.minY,
            "the line on losing your place above what counts as clean")
        XCTAssertTrue(app.buttons["Clean"].isHittable, "Clean in view under it")

        // Act: the cold run marked
        let cleanWas = app.buttons["Clean"].frame
        app.buttons["Clean"].click()

        // Assert: the line on losing your place gone, Clean and Miss where
        // the hand found them
        XCTAssertTrue(lostYourPlace.disappears(within: 5), "the cold run marked")
        XCTAssertEqual(
            app.buttons["Clean"].frame.minY, cleanWas.minY, accuracy: 1, "Clean kept its place")
    }
}
