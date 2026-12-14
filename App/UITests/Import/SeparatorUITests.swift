import XCTest

/// The instrument separator, as the Import screen offers it: one download
/// for every window, offered in reach while songs wait for it, tried
/// again when it fails, and a separator that won't start tried again.
final class SeparatorUITests: UITestCase {
    /// The instrument separator's download, paused and resumed, is the
    /// app's, not a window's: Pause in a second window pauses the one
    /// download every window shows. The app's only check that every
    /// window gets the same model (PracticeKitApp); SeparationModelTests
    /// and ImportRunnerModelTests pin how windows share it.
    @MainActor
    func testTheModelDownloadPausesAndResumesInEveryWindow() throws {
        // Arrange: the model downloads until it is paused
        let app = FixtureLibrary(songs: ["Song A"], importHolds: .modelDownload).launch()
        app.outlines["Songs"].staticTexts["Import"].click()
        let pause = app.buttons["Pause Download"]
        XCTAssertTrue(pause.appears(within: 10), "the download shown")

        // Act: pause
        pause.click()

        // Assert: paused, to carry on from there
        let resume = app.buttons["Resume Download"]
        XCTAssertTrue(resume.appears(within: 5), "the download paused")

        // Act: resume
        resume.click()

        // Assert: downloading again
        XCTAssertTrue(pause.appears(within: 5), "the download resumed")

        // Act: pause it from a second window
        let (front, back) = openSecondWindow(in: app)
        front.outlines["Songs"].staticTexts["Import"].click()
        let pauseInFront = front.buttons["Pause Download"]
        XCTAssertTrue(pauseInFront.appears(within: 10), "the same download in the second window")
        pauseInFront.click()

        // Assert: paused in the first window too
        XCTAssertTrue(
            back.buttons["Resume Download"].appears(within: 5), "paused in the first window")
    }

    /// Songs waiting for the model offer its download on the Import
    /// screen, in reach at the window's first size, and it imports them.
    @MainActor
    func testSongsWaitingForTheModelOfferItsDownloadInReach() throws {
        // Arrange: a song to import, the model missing, the question put off
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .modelMissing
        )
        .launch()
        let notNow = app.buttons["Not Now"]
        XCTAssertTrue(notNow.appears(within: 10), "asked to download the separator")
        notNow.click()

        // Act: the Import screen, as it opens
        let download = app.buttons["Download Separator"]

        // Assert: offered, and in reach, the sidebar from its top
        XCTAssertTrue(download.appears(within: 5), "the download offered")
        let window = app.windows.firstMatch
        XCTAssertTrue(
            app.outlines["Songs"].staticTexts["Today"].isInReach(in: window),
            "the sidebar from its top")
        XCTAssertTrue(download.isInReach(in: window), "Download Separator in reach")

        // Act: download it
        download.click()

        // Assert: the song waiting imports
        XCTAssertTrue(app.staticTexts["Imported"].appears(within: 30), "the song imported")
    }

    /// A window's question goes, unanswered, once another window downloads
    /// the separator. The app's only check that the question follows the
    /// window's run (AsksToDownload); ImportRunnerModelTests'
    /// aWindowStopsAskingOnceAnotherDownloadsTheModel pins the run's side.
    @MainActor
    func testTheQuestionGoesOnceAnotherWindowDownloadsTheSeparator() throws {
        // Arrange: the first window asking; a second, in front, asking too
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .modelMissing
        ).launch()
        XCTAssertTrue(app.buttons["Not Now"].appears(within: 10), "the first window asking")
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.appears(within: 10), "a second window")
        let front = app.windows.element(boundBy: 0)
        XCTAssertTrue(front.buttons["Not Now"].appears(within: 10), "the second window asking")

        // Act: Download, Return's, in the second window
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(front.buttons["Not Now"].disappears(within: 5), "answered in front")
        XCTAssertTrue(
            back.buttons["Not Now"].disappears(within: 10), "the first window's question gone")
    }

    /// A download that failed offers Try Again, in reach at the window's
    /// first size. The question names the download's size on its button.
    @MainActor
    func testAFailedDownloadOffersTryAgainInReach() throws {
        // Arrange: a song to import, the model missing, and no connection
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .modelDownloadFails
        ).launch()
        let download = app.buttons["Download 1\u{00A0}MB"]
        XCTAssertTrue(download.appears(within: 10), "asked, the size on the button")

        // Act
        download.click()

        // Assert
        let tryAgain = app.buttons["Try Again"]
        XCTAssertTrue(tryAgain.appears(within: 10), "the failure said, with Try Again")
        XCTAssertTrue(tryAgain.isInReach(in: app.windows.firstMatch), "Try Again in reach")
    }

    /// A separator that won't start keeps every song waiting for it, its
    /// box alone saying why, with Try Again in reach, which imports them
    /// all: the song that met it fails no more than the rest.
    @MainActor
    func testASeparatorThatWontStartIsTriedAgainForTheSongsWaiting() throws {
        // Arrange: two songs; the separator won't start the first time
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One", "Song Two"],
            importHolds: .separatorWontStartOnce
        ).launch()
        let queue = app.importQueue
        let tryAgain = app.buttons["Try Again"]
        XCTAssertTrue(tryAgain.appears(within: 15), "the separator's box, with Try Again")
        XCTAssertTrue(tryAgain.isInReach(in: app.windows.firstMatch), "Try Again in reach")
        let waiting = queue.staticTexts.matching(
            .words(beginning: "Waiting for the instrument separator"))
        XCTAssertTrue(
            eventually(within: 5, for: "both songs waiting for the separator") {
                waiting.count == 2
            })
        let said = app.staticTexts.matching(.words(containing: "couldn't start"))
        XCTAssertEqual(said.count, 1, "why, said once, in the box")

        // Act
        tryAgain.click()

        // Assert: both imported
        let imported = queue.staticTexts.matching(.words(beginning: "Imported"))
        XCTAssertTrue(
            eventually(within: 30, for: "both songs imported") { imported.count == 2 })
    }
}
