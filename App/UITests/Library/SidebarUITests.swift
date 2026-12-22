import XCTest

/// The sidebar: every row in reach, however many songs it lists.
final class SidebarUITests: UITestCase {
    /// The last song of a sidebar too full to show it whole scrolls clear
    /// of Settings… at the sidebar's foot, and opens when clicked: the
    /// link sits in a bar the list scrolls under, never over its last row.
    @MainActor
    func testTheLastSongOfAFullSidebarScrollsClearOfSettingsAndOpens() throws {
        // Arrange: more songs than the sidebar shows at the window's first
        // size, all but the last without tracks, as they need none to list
        let app = FixtureLibrary(
            songs: ["Song N"], songsWithoutStems: "ABCDEFGHIJKLM".map { "Song \($0)" }
        ).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].appears(within: 10), "the songs listed")
        let last = sidebar.staticTexts["Song N"]
        let foot = app.buttons["Settings…"]
        XCTAssertTrue(foot.exists, "Settings… at the sidebar's foot")
        XCTAssertTrue(
            !last.exists || last.frame.minY >= foot.frame.minY,
            "the last song starts out of sight, so the sidebar must scroll to it")

        // Act: the sidebar scrolled to its end, then its last song clicked
        sidebar.scroll(byDeltaX: 0, deltaY: -2000)
        XCTAssertTrue(last.appears(within: 5), "the last song scrolled into sight")
        last.click()

        // Assert: the click reached the song, not Settings…
        XCTAssertTrue(app.windows["Song N"].appears(within: 10), "the last song opens")
    }
}
