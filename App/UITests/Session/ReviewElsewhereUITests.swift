import XCTest

/// The review's run marked on another screen than the session's, its
/// player closed: answered there, and taken as that player last showed it.
final class ReviewElsewhereUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAMissOnAnotherScreenIsAnsweredFromThere() throws {
        // Arrange: on the review, then over to Play, as a pedal leaves it
        let app = launchToTheReview()
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: Miss, and once the question takes answers, Return
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it kept going
        XCTAssertTrue(
            app.staticTexts["You kept going: that's the skill."].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPartsRunMarkedOnAnotherScreenKeepsItsPart() throws {
        // Arrange: on the play-through of one part, the Verse, then over
        // to Play
        let app = launchToAOnePartPlayThrough()
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: a miss that kept going, and back
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it slipped in the Verse, the one part it played
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate.text(beginning: "Only that first run counts. Loop the Verse")
            ).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPartRenamedOnTheStepIsTheOneMarkedOnAnotherScreen() throws {
        // Arrange: on the play-through of one part, the Verse, renamed
        // the Intro there, then over to Play
        let app = launchToAOnePartPlayThrough()
        renameTheVerse(to: "Intro", in: app)
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate.text(
                    beginning: "This step has time for one part of Song Long Parts: the Intro")
            ).firstMatch.waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: a miss that kept going, and back
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it slipped in the part as named when it was played
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate.text(beginning: "Only that first run counts. Loop the Intro")
            ).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPartRenamedOnTheSongsPageIsTheOneMarkedOnAnotherScreen() throws {
        // Arrange: on the play-through of one part, the Verse; over to the
        // song's own page, the Verse renamed the Intro there, then to Play
        let app = launchToAOnePartPlayThrough()
        app.outlines["Songs"].staticTexts["Song Long Parts"].click()
        renameTheVerse(to: "Intro", in: app)
        XCTAssertTrue(
            app.buttons.matching(NSPredicate.text(beginning: "Intro, ")).firstMatch
                .waitForExistence(
                    timeout: 5))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: a miss that kept going, and back
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it slipped in the part as last named
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate.text(beginning: "Only that first run counts. Loop the Intro")
            ).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheStepsSetUpStandsWhenTheSongsPageIsOnlyLookedAt() throws {
        // Arrange: on the review of a learned song whose tempo is known,
        // set up as it asks; over to the song's own page, nothing played
        // there, then to Play
        let app = launchToTheReviewOfALearnedSong("Song 120")
        app.buttons["Set Full Speed, Guitar Off"].click()
        XCTAssertTrue(
            app.staticTexts[
                "The song's guitar is off, and everything but drums, bass and vocals with it."
            ]
            .waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "the song loaded")
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: Clean, and back
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: clean as the step set it up, its guitar off
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate.text(beginning: "You still know Song 120"))
                .firstMatch.waitForExistence(timeout: 5))
    }
}
