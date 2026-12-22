import XCTest

/// The Edit menu, read by its items' actions: "undo:" or "redo:", as
/// their accessibility titles stay "Undo" and "Redo" whatever the step
/// they would take is named.
extension XCUIApplication {
    /// Whether Edit offers the item for `action`, read with the menu
    /// open, as its items are checked as it opens.
    @MainActor
    func isEditItemEnabled(
        _ action: String, file: StaticString = #filePath, line: UInt = #line
    ) -> Bool {
        menuBars.menuBarItems["Edit"].click()
        let item = menuItems[action]
        XCTAssertTrue(item.appears(within: 5), "Edit opens", file: file, line: line)
        let isEnabled = item.isEnabled
        typeKey(.escape, modifierFlags: [])
        return isEnabled
    }
}
