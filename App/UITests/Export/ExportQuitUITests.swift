import XCTest
import notify

/// Quit meeting the export's sheet, which AppKit's own Quit refuses
/// without asking the app: Quit asks first while an export, or a copy of
/// its mixes, runs, stops it for PracticeKit to quit as it ends, closes a
/// sheet with nothing running, and touches nothing while another sheet
/// waits for an answer; the Dock's Quit and the quit event of Log Out
/// and Restart, simulated, alike. Which mode does what is
/// `ExportStopToQuitTests`'; `QuitCommand` and `QuitEvent` reading it
/// are the glue, which only these tests check.
final class ExportQuitUITests: UITestCase {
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

    /// Asked while the export runs, Escape keeps it going; Stop and Quit
    /// stops it, the sheet saying PracticeKit quits once the mix in hand
    /// is made, Quit again asking nothing, and then PracticeKit quits.
    @MainActor
    func testQuittingAsksAboutAnExportRunningThenStopsItAndQuits() throws {
        // Arrange: an export whose mix in hand is held
        let app = openExportSheet(holding: .export)
        app.buttons["Export"].click()
        let stop = app.sheets.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 10), "the export running")
        let alert = app.dialogs.firstMatch
        let text = { (root: XCUIElement, said: String) in
            root.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch
        }
        let said =
            "If you quit now, the export stops once the mix being made is finished, and then "
            + "PracticeKit quits. The mixes made so far are kept, and next time you export, "
            + "PracticeKit makes only the mixes still missing."

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked about the export running
        XCTAssertTrue(alert.buttons["Keep Exporting"].appears(within: 5), "asked, running")
        XCTAssertTrue(text(alert, "Practice mixes are still being made.").exists, "its title")
        XCTAssertTrue(text(alert, said).exists, "what Quit does to it")
        XCTAssertTrue(alert.buttons["Stop and Quit"].exists, "Stop and Quit offered")

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: still exporting
        XCTAssertTrue(alert.disappears(within: 5), "the question gone")
        XCTAssertTrue(stop.isEnabled, "still exporting")

        // Act: Quit, and Stop and Quit
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(alert.buttons["Stop and Quit"].appears(within: 5), "asked again")
        alert.buttons["Stop and Quit"].click()

        // Assert: stopping, for PracticeKit to quit
        let pending = text(
            app.sheets.firstMatch, "Stopping after this mix, then PracticeKit quits.")
        XCTAssertTrue(pending.appears(within: 5), "the sheet says Quit waits for the mix")

        // Act: Quit again
        app.typeKey("q", modifierFlags: .command)

        // Assert: nothing asked, and PracticeKit quits once the mix is made
        XCTAssertTrue(alert.staysAway(for: 2), "Quit again asks nothing")
        XCTAssertTrue(pending.exists, "still stopping for Quit")
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30), "quit once the mix was made")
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

    /// Another window's sheet waits for the person's answer, so Quit
    /// can't happen: it is refused, as AppKit refuses it, asking nothing
    /// and leaving the export running, rather than stopping it for a Quit
    /// that never comes.
    @MainActor
    func testQuittingWithAnotherWindowsSheetUpLeavesTheExportRunning() throws {
        // Arrange: an export running, and a second window's report sheet up
        let app = openExportSheet(holding: .export)
        app.buttons["Export"].click()
        let stop = app.sheets.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 10), "the export running")
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10), "a second window")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(
            app.sheets.staticTexts["Share Practice Report"].appears(within: 10),
            "the second window's report sheet up")

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert
        XCTAssertTrue(app.dialogs.firstMatch.staysAway(for: 2), "nothing asked")
        XCTAssertTrue(stop.isEnabled, "the export still running")
        XCTAssertEqual(app.state, .runningForeground, "PracticeKit still running")
    }

    /// The Dock's Quit, which reaches PracticeKit as the quit event, not
    /// as ⌘Q, meets the export as ⌘Q does, where AppKit refused it
    /// unasked under the sheet: asked first, and Keep Exporting keeps it
    /// running. Log Out and Restart send the same event.
    @MainActor
    func testTheDocksQuitAsksAboutAnExportRunning() throws {
        // Arrange
        let app = openExportSheet(holding: .export)
        app.buttons["Export"].click()
        let stop = app.sheets.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 10), "the export running")

        // Act
        quitFromTheDock()

        // Assert
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["Keep Exporting"].appears(within: 5), "asked, running")
        alert.buttons["Keep Exporting"].click()
        XCTAssertTrue(alert.disappears(within: 5), "the question gone")
        XCTAssertTrue(stop.isEnabled, "still exporting")
    }

    /// With no sheet up, the Dock's Quit is AppKit's own, as is every
    /// logout's, handed back by the app: PracticeKit quits.
    @MainActor
    func testTheDocksQuitWithNoSheetQuits() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the library open")

        // Act
        quitFromTheDock()

        // Assert
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit")
    }

    /// Asked while a copy of many songs' mixes runs, Quit says so, in
    /// words of its own, and Return keeps it copying, as a Quit pressed
    /// by a slip stops nothing.
    @MainActor
    func testQuittingAsksAboutACopyRunning() throws {
        // Arrange: a copy of the export's mixes running
        let app = FixtureLibrary(songs: ["Song A"], heldExport: .copy).launch()
        let copying = app.sheets.staticTexts["Copying the mixes of Song A…"]
        XCTAssertTrue(copying.appears(within: 10), "the copy running")
        let alert = app.dialogs.firstMatch
        let said =
            "If you quit now, the copy stops once the mix being copied is finished, and then "
            + "PracticeKit quits. The folder you chose keeps the mixes copied so far, and "
            + "choosing Copy Mixes To… again finishes it."
        let text = { (words: String) in
            alert.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", words, words)
            ).firstMatch
        }

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked about the copy
        XCTAssertTrue(alert.buttons["Keep Copying"].appears(within: 5), "asked, copying")
        XCTAssertTrue(text("Practice mixes are still being copied.").exists, "its title")
        XCTAssertTrue(text(said).exists, "what Quit does to it")
        XCTAssertTrue(alert.buttons["Stop and Quit"].exists, "Stop and Quit offered")

        // Act: Return
        app.typeKey(.return, modifierFlags: [])

        // Assert: still copying
        XCTAssertTrue(alert.disappears(within: 5), "the question gone")
        XCTAssertTrue(copying.exists, "still copying")
        XCTAssertEqual(app.state, .runningForeground, "PracticeKit still running")
    }

    /// Log Out's quit event, simulated, asks about the export running as
    /// the Dock's Quit does; Stop and Quit stops it, and PracticeKit
    /// quits once the mix in hand is made. A real Log Out is never tried:
    /// it would end the person's session.
    @MainActor
    func testLogOutsQuitEventAsksAboutAnExportThenQuits() throws {
        // Arrange
        let app = openExportSheet(holding: .export)
        app.buttons["Export"].click()
        XCTAssertTrue(app.sheets.buttons["Stop"].appears(within: 10), "the export running")
        let alert = app.dialogs.firstMatch

        // Act: Log Out
        sendQuitEvent(.logOut)

        // Assert: asked
        XCTAssertTrue(alert.buttons["Stop and Quit"].appears(within: 5), "asked, running")

        // Act: Stop and Quit
        alert.buttons["Stop and Quit"].click()

        // Assert: quit once the mix was made
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 30), "quit once the mix was made")
    }

    /// Restart's quit event, simulated, with nothing running, is AppKit's
    /// own, handed back: PracticeKit quits. A real Restart is never
    /// tried.
    @MainActor
    func testRestartsQuitEventWithNothingRunningQuits() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the library open")

        // Act
        sendQuitEvent(.reallyLogOut)

        // Assert
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit")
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
