import XCTest

final class ImportUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAQueuedSongIsImportedIntoTheLibrary() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()

        // Assert
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.waitForExistence(timeout: 10))
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.outlines["Songs"].staticTexts["New Song"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAnImportedSongOpensInThePlayer() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let song = app.outlines["Songs"].staticTexts["New Song"]
        let clickable = expectation(
            for: NSPredicate(format: "isHittable == true"), evaluatedWith: song)
        wait(for: [clickable], timeout: 30)

        // Act
        song.click()

        // Assert
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheImportScreenPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], imports: ["New Song"]).launch()
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testTheEmptyImportScreenSaysWhatToDo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act
        app.outlines["Songs"].staticTexts["Import"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Choose Songs…"].exists)
    }

    @MainActor
    func testALowQualitySourceIsFlaggedAndStillImported() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["Lo-fi Demo@22050"]).launch()

        // Assert
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.waitForExistence(timeout: 10))
        let note = queue.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH %@", "Recorded at 22.05 kHz"))
        XCTAssertTrue(note.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))
    }

    @MainActor
    func testAnImportedSongCanBeImportedAgainAndFinishedSongsCleared() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))

        // Act: import it again, as asked, then clear the finished songs
        queue.buttons["Import Again"].click()
        let replace = app.sheets.buttons["Import Again"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        replace.click()
        let againImported = queue.staticTexts["Imported"].waitForExistence(timeout: 30)
        app.buttons["Clear Finished"].click()

        // Assert
        XCTAssertTrue(againImported)
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testImportingASongAgainAsksBeforeReplacingItsTracks() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))

        // Act: asked, then cancelled
        queue.buttons["Import Again"].click()
        let asked = app.sheets.staticTexts["Import “New Song” again?"].waitForExistence(timeout: 5)
        app.sheets.buttons["Cancel"].click()

        // Assert: the song left as it was
        XCTAssertTrue(asked)
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(queue.staticTexts["Imported"].exists)
    }

    @MainActor
    func testAnotherRecordingOfASongsNameIsImportedBesideItAndNamed() throws {
        // Arrange: New Song in the library, and a shorter New Song to import
        let app = FixtureLibrary(songs: ["New Song"], imports: ["New Song"]).launch()
        let queue = app.descendants(matching: .any)["Import Queue"]

        // Act
        let imported = queue.staticTexts[
            "Imported as “New Song 2”: a different recording from the New Song in your library"
        ].waitForExistence(timeout: 30)
        queue.buttons["Import Again"].click()

        // Assert: named where it went, and asked about by that name
        XCTAssertTrue(imported)
        XCTAssertTrue(
            app.sheets.staticTexts["Import “New Song 2” again?"].waitForExistence(timeout: 5))
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testAFileThatIsntAudioIsNotOfferedToImportAgain() throws {
        // Act
        let app = FixtureLibrary(songs: [], imports: ["Notes.pdf"]).launch()

        // Assert: why, and no way to try what can't work
        let queue = app.descendants(matching: .any)["Import Queue"]
        XCTAssertTrue(
            queue.staticTexts["PracticeKit can't import this kind of file."]
                .waitForExistence(timeout: 10))
        XCTAssertFalse(queue.buttons["Import Again"].exists)
    }

    @MainActor
    func testWhatAnalysisFoundIsShownWithTheSong() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let queue = app.descendants(matching: .any)["Import Queue"]

        // Act
        XCTAssertTrue(queue.staticTexts["Imported"].waitForExistence(timeout: 30))

        // Assert: found, not "so far", once imported; pitch, not tuning
        let found = queue.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH 'Found: ' AND value CONTAINS 'standard pitch (A = 440)'"))
        XCTAssertTrue(found.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAnImportedSongsInstrumentsCanBeHeardOneByOne() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], imports: ["New Song"]).launch()
        let listen = app.buttons["Listen to Drums of New Song"]
        XCTAssertTrue(listen.waitForExistence(timeout: 30))

        // Act
        listen.click()

        // Assert
        XCTAssertTrue(app.buttons["Stop Drums"].waitForExistence(timeout: 5))
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "stem-preview"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()
    }
}
