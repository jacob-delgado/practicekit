import XCTest

/// The sidebar's Trash section, as the Library suites read it. Its rows
/// carry no button of their own, so a song is in the Trash, and only
/// there, while the section shows and the song's title names one row of
/// the sidebar: the library's own row has gone.
extension XCUIApplication {
    /// The Trash section's header, there while the Trash holds a song.
    var trashSection: XCUIElement { outlines["Songs"].staticTexts["Trash"] }

    /// Whether the sidebar comes to list `title` in the Trash only within
    /// `timeout` seconds.
    @MainActor
    func listsInTheTrashOnly(_ title: String, within timeout: TimeInterval = 10) -> Bool {
        let rows = outlines["Songs"].staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", title, title))
        return trashSection.appears(within: timeout)
            && eventually(within: timeout, for: "\(title) to leave the library's rows") {
                rows.count == 1
            }
    }
}
