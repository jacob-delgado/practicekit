import XCTest
import notify

/// Quit as on any Mac, its questions the app delegate's (`QuitSaves`):
/// ⌘Q, the Dock's Quit and the quit event of Log Out and Restart,
/// simulated, all take the same way. A sheet whose export, or copy of
/// its mixes, is still working refuses them, as AppKit refuses Quit under
/// a sheet, unasked, and the work goes on; on the export's choices, or
/// once its work has ended, Quit closes the sheet and quits. The app
/// menu's Quit is AppKit's own, Quit and Keep Windows its Option
/// alternate. Which of the export's modes works is `ExportRunTests`'
/// (`isWorking`); the sheet's `presentationPreventsAppTermination`
/// reading it is the glue, which only these tests check.
final class QuitUITests: UITestCase {
    /// Song A's export sheet open, what of an export is held as `held`
    /// says.
    @MainActor
    private func openExportSheet(
        holding held: FixtureLibrary.HeldExport? = nil, file: StaticString = #filePath,
        line: UInt = #line
    ) -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"], heldExport: held).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(
            app.buttons["Play"].appears(within: 10), "Song A open", file: file, line: line)
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(
            app.staticTexts["Export Practice Mixes"].appears(within: 10), "the export's sheet open",
            file: file, line: line)
        return app
    }

    /// While the export runs, ⌘Q, the Dock's Quit and Log Out's quit
    /// event are refused, and while it stops, finishing the mix in hand,
    /// ⌘Q is too: nothing is asked, the sheet stays, and the export goes
    /// on. Once it has stopped, ⌘Q closes the sheet and quits.
    @MainActor
    func testQuitIsRefusedWhileTheExportWorksThenQuitsOnceItStopped() throws {
        // Arrange: an export whose mix in hand is held
        let app = openExportSheet(holding: .export)
        app.buttons["Export"].click()
        let stop = app.sheets.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 10), "the export running")

        // Act: ⌘Q
        app.typeKey("q", modifierFlags: .command)

        // Assert: refused, the export running
        assertQuitRefused(app, still: stop, by: "⌘Q")
        XCTAssertTrue(stop.isEnabled, "the export still running")

        // Act: the Dock's Quit
        quitFromTheDock()

        // Assert: refused alike
        assertQuitRefused(app, still: stop, by: "the Dock's Quit")

        // Act: Log Out's quit event
        sendQuitEvent(.logOut)

        // Assert: refused alike
        assertQuitRefused(app, still: stop, by: "Log Out")

        // Act: Stop, then ⌘Q while the mix in hand is made
        stop.click()
        let stopping = app.sheets.staticTexts["Stopping after this mix…"]
        XCTAssertTrue(stopping.appears(within: 5), "stopping")
        app.typeKey("q", modifierFlags: .command)

        // Assert: refused while it stops
        assertQuitRefused(app, still: stopping, by: "⌘Q while stopping")

        // Act: ⌘Q once it has stopped
        XCTAssertTrue(app.sheets.buttons["Done"].appears(within: 20), "stopped")
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit once the export stopped")
    }

    /// An export's end, which Stop ended, offering Export Again: Quit
    /// closes its sheet and asks about a song still importing, and Keep
    /// Importing, staying, brings the sheet back as it was, its end and
    /// Export Again kept. The run's rule is `ExportRunQuitTests`'
    /// (`quitPuttingAnEndAwayKeepsItToBringBack`); `ExportModel`'s
    /// binding, which Quit closes the sheet by, and Quit bringing it back
    /// (`QuitSaves`) are the glue only this test checks.
    @MainActor
    func testQuitAnsweredToStayBringsBackTheExportsEnd() throws {
        // Arrange: Song One importing, held, and Song A's export stopped
        let app = FixtureLibrary(
            songs: ["Song A"], imports: ["Song One"], importHolds: .separation,
            heldExport: .export
        ).launch()
        XCTAssertTrue(app.importQueue.buttons["Stop"].appears(within: 15), "Song One importing")
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A open")
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.sheets.buttons["Export"].appears(within: 10), "the export's sheet open")
        app.sheets.buttons["Export"].click()
        let stop = app.sheets.buttons["Stop"]
        XCTAssertTrue(stop.satisfies(within: 10) { $0.isEnabled }, "the export running")
        stop.click()
        let exportAgain = app.sheets.buttons["Export Again"]
        XCTAssertTrue(exportAgain.appears(within: 20), "the export's end, offering Export Again")
        let alert = app.dialogs.firstMatch

        // Act: ⌘Q
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked about Song One
        XCTAssertTrue(alert.buttons["Keep Importing"].appears(within: 10), "asked at Quit")

        // Act: Keep Importing
        alert.buttons["Keep Importing"].click()

        // Assert: the sheet back on the end, as it was
        XCTAssertTrue(alert.disappears(within: 5), "the question gone")
        XCTAssertTrue(exportAgain.appears(within: 5), "Export Again kept")
        XCTAssertTrue(
            app.sheets.staticTexts["Stopped before any mixes were made."].exists,
            "the export's end kept")
    }

    /// Two windows: one's export runs, so its sheet refuses Quit; the
    /// other's sheet shows its export's end. ⌘Q is refused, unasked, and
    /// the other window's end is still there: never put away by a Quit
    /// that never came to ask (`QuitSaves.mayQuit`), with nothing to bring
    /// it back. Checked with either window in front, as SwiftUI doesn't
    /// say in which order it asks the windows' sheets.
    @MainActor
    func testQuitOneWindowsExportRefusesLeavesTheOthersEnd() throws {
        // Arrange: the first window's export stopped, on its end, and a
        // second window's running, in front
        let app = FixtureLibrary(songs: ["Song A"], heldExport: .export).launch()
        let first = app.windows.element(boundBy: 0)
        XCTAssertTrue(first.outlines["Songs"].staticTexts["Song A"].appears(within: 10))
        let ended = app.windows[first.identifier]
        startExport(of: "Song A", in: ended, of: app)
        ended.sheets.buttons["Stop"].click()
        let exportAgain = ended.sheets.buttons["Export Again"]
        XCTAssertTrue(exportAgain.appears(within: 20), "the first window's end")
        let (front, _) = openSecondWindow(in: app)
        let working = app.windows[front.identifier]
        startExport(of: "Song A", in: working, of: app)
        let stop = working.sheets.buttons["Stop"]
        let report = ended.sheets.staticTexts["Stopped before any mixes were made."]

        // Act: quit, the working window in front
        app.typeKey("q", modifierFlags: .command)

        // Assert: refused, and the other window's end kept
        assertQuitRefused(app, still: stop, by: "⌘Q, the working window in front")
        XCTAssertTrue(exportAgain.exists, "the first window's end kept")
        XCTAssertTrue(report.exists, "its report kept")

        // Act: quit, the ended window in front
        clickForward(ended, from: working, in: app)
        app.typeKey("q", modifierFlags: .command)

        // Assert: refused, and the end in front kept
        assertQuitRefused(app, still: stop, by: "⌘Q, the ended window in front")
        XCTAssertTrue(exportAgain.exists, "the end in front kept")
        XCTAssertTrue(report.exists, "its report kept, in front")
    }

    /// Brings `window` in front by a click on the strip of it that
    /// `cover`, cascaded down and right of it, leaves showing: ⌘` doesn't
    /// move past a window showing a sheet.
    @MainActor
    private func clickForward(
        _ window: XCUIElement, from cover: XCUIElement, in app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        let under = window.frame
        let over = cover.frame
        let showing: CGVector
        if over.minY - under.minY >= 8 {
            showing = CGVector(dx: under.width / 2, dy: (over.minY - under.minY) / 2)
        } else if over.minX - under.minX >= 8 {
            showing = CGVector(dx: (over.minX - under.minX) / 2, dy: under.height / 2)
        } else {
            XCTFail(
                "no strip of the window behind shows: \(under), \(over)", file: file, line: line)
            return
        }
        window.coordinate(withNormalizedOffset: .zero).withOffset(showing).click()
        XCTAssertTrue(
            eventually(within: 5, for: "the window clicked in front") {
                app.windows.element(boundBy: 0).identifier == window.identifier
            }, "the window clicked in front", file: file, line: line)
    }

    /// Starts exporting `song` from `window`, in front, its mix in hand
    /// held, and waits until it runs.
    @MainActor
    private func startExport(
        of song: String, in window: XCUIElement, of app: XCUIApplication,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        window.outlines["Songs"].staticTexts[song].click()
        XCTAssertTrue(
            window.buttons["Play"].appears(within: 10), "\(song) open", file: file, line: line)
        app.typeKey("e", modifierFlags: .command)
        let export = window.sheets.buttons["Export"]
        XCTAssertTrue(export.appears(within: 10), "the export's sheet open", file: file, line: line)
        export.click()
        XCTAssertTrue(
            window.sheets.buttons["Stop"].satisfies(within: 10) { $0.isEnabled },
            "the export running", file: file, line: line)
    }

    /// The sheet on its choices, nothing running: Quit closes it and
    /// quits, as it would with no sheet.
    @MainActor
    func testQuittingFromTheExportsChoicesClosesItAndQuits() throws {
        // Arrange
        let app = openExportSheet()

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit")
    }

    /// While a copy of many songs' mixes runs, and while it stops,
    /// finishing the mix in hand, Quit is refused as during an export,
    /// the copy going on.
    @MainActor
    func testQuitIsRefusedWhileACopyWorks() throws {
        // Arrange: a copy of the export's mixes running
        let app = FixtureLibrary(songs: ["Song A"], heldExport: .copy).launch()
        let copying = app.sheets.staticTexts["Copying the mixes of Song A…"]
        XCTAssertTrue(copying.appears(within: 10), "the copy running")

        // Act: ⌘Q
        app.typeKey("q", modifierFlags: .command)

        // Assert: refused, still copying
        assertQuitRefused(app, still: copying, by: "⌘Q")

        // Act: the Dock's Quit
        quitFromTheDock()

        // Assert: refused alike
        assertQuitRefused(app, still: copying, by: "the Dock's Quit")

        // Act: Stop, then ⌘Q while the mix in hand is copied
        app.sheets.buttons["Stop"].click()
        let stopping = app.sheets.staticTexts["Stopping after copying this mix…"]
        XCTAssertTrue(stopping.appears(within: 5), "stopping")
        app.typeKey("q", modifierFlags: .command)

        // Assert: refused while it stops
        assertQuitRefused(app, still: stopping, by: "⌘Q while stopping")
    }

    /// The app menu's Quit is AppKit's own, with Quit and Keep Windows,
    /// ⌥⌘Q, as its Option alternate. It isn't pressed: the windows it
    /// keeps would open at the next test's launch.
    @MainActor
    func testQuitAndKeepWindowsIsQuitsOptionAlternate() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the library open")
        app.menuBars.menuBarItems["PracticeKit"].click()
        XCTAssertTrue(app.menuItems["Quit PracticeKit"].appears(within: 5), "the app menu open")

        // Act: Option held
        var keepsWindows = false
        XCUIElement.perform(withKeyModifiers: .option) {
            keepsWindows = app.menuItems["Quit and Keep Windows"].appears(within: 5)
        }

        // Assert
        XCTAssertTrue(keepsWindows, "Quit and Keep Windows with Option held")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// With nothing to ask about, the Dock's Quit quits at once, as
    /// every logout's does.
    @MainActor
    func testTheDocksQuitWithNoSheetQuits() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the library open")

        // Act
        quitFromTheDock()

        // Assert
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "quit")
    }

    /// Restart's quit event, simulated, with nothing to ask about, quits
    /// at once. A real Restart is never tried: it would end the person's
    /// session.
    @MainActor
    func testRestartsQuitEventWithNothingRunningQuits() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the library open")

        // Act
        sendQuitEvent(.reallyLogOut)

        // Assert
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "quit")
    }

    /// With no sheet up, the Dock's Quit and Log Out's quit event ask
    /// what ⌘Q asks: songs still importing, Keep Importing keeping them
    /// going, and Quit Anyway quits. The question comes from the
    /// background, PracticeKit left where it was, so it's answered with a
    /// click: Escape goes to the app in front.
    @MainActor
    func testTheDocksQuitAndLogOutAskAboutSongsImporting() throws {
        // Arrange: Song One holds separating, so Song Two waits
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        XCTAssertTrue(app.buttons["Don't Import"].appears(within: 10), "Song Two waiting")
        let alert = app.dialogs.firstMatch

        // Act: the Dock's Quit
        quitFromTheDock()

        // Assert: asked
        XCTAssertTrue(alert.buttons["Keep Importing"].appears(within: 5), "asked from the Dock")
        XCTAssertTrue(alert.buttons["Quit Anyway"].exists, "Quit Anyway offered")

        // Act: Keep Importing
        alert.buttons["Keep Importing"].click()

        // Assert: kept importing
        XCTAssertTrue(alert.disappears(within: 5), "the question gone")
        XCTAssertTrue(app.buttons["Don't Import"].exists, "Song Two still waiting")

        // Act: Log Out's quit event
        sendQuitEvent(.logOut)

        // Assert: asked again
        XCTAssertTrue(alert.buttons["Quit Anyway"].appears(within: 5), "asked at Log Out")

        // Act: Quit Anyway
        alert.buttons["Quit Anyway"].click()

        // Assert: quit
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit")
    }

    /// A change waiting its half second to be saved is saved by Quit,
    /// which then quits unasked, and the song opens with it next time:
    /// in its own library, though another run of the UI tests, launched
    /// meanwhile, made a newer one in the temporary folder they share.
    @MainActor
    func testQuittingSavesAChangeWaitingThenQuits() throws {
        // Arrange: Song A slowed, its speed not saved yet
        let app = FixtureLibrary(songs: ["Song A"], anotherRunLaunches: true).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A open")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5), "the key slows it")

        // Act: Quit at once
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "quit")

        // Act: open it again
        app.relaunch()
        let song = app.outlines["Songs"].staticTexts["Song A"]
        XCTAssertTrue(song.appears(within: 10), "the library open again")
        song.click()

        // Assert: saved
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 10), "Song A's speed was saved")
    }

    /// Quit was refused, as AppKit refuses it under a sheet still
    /// working: nothing asked, PracticeKit running, and `working`, which
    /// shows the work going on, still there.
    @MainActor
    private func assertQuitRefused(
        _ app: XCUIApplication, still working: XCUIElement, by quit: String,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            app.dialogs.firstMatch.staysAway(for: 2), "\(quit): nothing asked", file: file,
            line: line)
        XCTAssertTrue(working.exists, "\(quit): the work going on", file: file, line: line)
        XCTAssertNotEqual(
            app.state, .notRunning, "\(quit): PracticeKit running", file: file, line: line)
    }

    /// Chooses Quit in PracticeKit's menu in the Dock: the running copy,
    /// which comes after one kept in the Dock.
    @MainActor
    private func quitFromTheDock(file: StaticString = #filePath, line: UInt = #line) {
        let dock = XCUIApplication(bundleIdentifier: "com.apple.dock")
        let icons = dock.descendants(matching: .dockItem).matching(identifier: "PracticeKit")
        XCTAssertTrue(
            icons.firstMatch.appears(within: 5), "PracticeKit in the Dock", file: file, line: line)
        let icon = icons.element(boundBy: icons.count - 1)
        XCTAssertTrue(
            icon.isHittable,
            "PracticeKit's Dock icon in reach: with the Dock hidden (System Settings › Desktop & "
                + "Dock › Automatically hide and show the Dock), it isn't", file: file, line: line)
        icon.rightClick()
        let quit = dock.menuItems["Quit"]
        XCTAssertTrue(quit.appears(within: 5), "the Dock's menu open", file: file, line: line)
        // At its place: XCTest's click opens the menu again first, which
        // the Dock's open menu refuses.
        quit.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
    }

    /// Has the app send itself the quit event for `reason`, as
    /// loginwindow sends it at Log Out or Restart.
    @MainActor
    private func sendQuitEvent(
        _ reason: UITestQuitSignal.Reason, file: StaticString = #filePath, line: UInt = #line
    ) {
        let name = UITestQuitSignal.eventName(token: UITestQuitSignal.runToken, reason: reason)
        XCTAssertEqual(
            notify_post(name), UInt32(NOTIFY_STATUS_OK), "the quit event asked for", file: file,
            line: line)
    }
}
