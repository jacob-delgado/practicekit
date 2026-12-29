import XCTest

/// A menu bar menu, read with it open, as its items are checked as it
/// opens.
extension XCUIApplication {
    /// Which of `items` the menu bar's `menu` offers. An item in a submenu
    /// is named by its path, "Song Status › Mastered", and read with the
    /// submenu open: a submenu's title stays available whatever its items
    /// offer, as the HIG asks, so what it offers is read in its items.
    @MainActor
    func enabledItems(
        in menu: String, of items: [String], file: StaticString = #filePath, line: UInt = #line
    ) -> [String] {
        menuBars.menuBarItems[menu].click()
        let enabled = items.filter { path in
            let steps = path.components(separatedBy: " › ")
            for submenu in steps.dropLast() { menuBars.menuItems[submenu].hover() }
            let item = menuBars.menuItems[steps.last ?? path]
            XCTAssertTrue(
                item.appears(within: 5), "\(menu) › \(path) is listed", file: file, line: line)
            return item.isEnabled
        }
        // Closes every menu open, a submenu and the menu holding it.
        typeKey(.escape, modifierFlags: [])
        return enabled
    }

    /// The titles of the menu bar's `menu`, in order, read with it open:
    /// its own items, a separator's title empty, never a submenu's items.
    @MainActor
    func titles(inMenu menu: String) -> [String] {
        let item = menuBars.menuBarItems[menu]
        item.click()
        let titles = item.menus.firstMatch.children(matching: .menuItem)
            .allElementsBoundByIndex.map(\.title)
        typeKey(.escape, modifierFlags: [])
        return titles
    }
}
