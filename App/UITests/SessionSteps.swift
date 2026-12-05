import XCTest

/// Ending a session in a UI test, the way a person does.
extension XCUIApplication {
    /// Stops the session from the bar and confirms: what was practiced is
    /// kept, and the summary opens.
    @MainActor
    func stopSession() {
        let stop = groups["PlayerBar"].buttons["Stop Session"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.click()
        let confirm = dialogs.buttons["Stop"].exists ? dialogs.buttons["Stop"] : buttons["Stop"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.click()
        XCTAssertTrue(sheets.buttons["Done"].waitForExistence(timeout: 5))
    }

    /// Steps to the last step and finishes, saving the session; the summary
    /// opens.
    @MainActor
    func finishSession() {
        let bar = groups["PlayerBar"]
        let finish = bar.buttons["Finish and Save"]
        XCTAssertTrue(bar.buttons["Stop Session"].waitForExistence(timeout: 10))
        for _ in 0..<20 where !finish.exists {
            typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        finish.click()
        XCTAssertTrue(sheets.buttons["Done"].waitForExistence(timeout: 5))
    }
}
