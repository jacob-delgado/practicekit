import XCTest

/// Takes the journal keeps whose recordings can't be played, and Delete
/// where it asks first: a missing take's, and any on a drive with no
/// Trash.
final class UnplayableTakesUITests: UITestCase {
    /// A take the journal keeps whose recording can't be played is
    /// listed, with Try Again and Delete: one whose recording was
    /// damaged, and one whose recording is missing, as on a song's drive
    /// not connected. Delete moves the recording to the Trash, and Edit ›
    /// Undo puts it back; a missing one's asks first, as it leaves every
    /// library's list. `TakeFilesTests` pins which takes can't play and
    /// the Trash, and `TakeDeletionTests` the order of a delete and its
    /// Undo; the player listing the journal's rows
    /// (`PlayerModel.loadTakes`), and Delete and its Undo going through
    /// them (`deleteTake`), are the glue.
    @MainActor
    func testATakeThatCantBePlayedIsSaidAndCanBeDeleted() throws {
        // Arrange: a song with a take whose recording was damaged, and
        // one whose recording is missing
        let app = FixtureLibrary(songs: ["Song Unplayable"]).launch()
        let unreadable = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "its recording can't be read",
                "its recording can't be read")
        ).firstMatch
        let missing = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "its recording isn't in",
                "its recording isn't in")
        ).firstMatch
        let delete = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Delete the Take from"))
        let tryAgain = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Try Again for the Take from"))

        // Act: open the song
        app.outlines["Songs"].staticTexts["Song Unplayable"].click()

        // Assert: both said, each with Try Again and the way to delete it
        XCTAssertTrue(unreadable.appears(within: 10), "the damaged take said")
        XCTAssertTrue(missing.exists, "the missing take said")
        XCTAssertEqual(delete.count, 2, "a Delete for each")
        XCTAssertEqual(tryAgain.count, 2, "a Try Again for each, named for its take")
        try app.auditAccessibility()

        // Act: delete the damaged take, then undo it
        delete.firstMatch.click()
        XCTAssertTrue(unreadable.disappears(within: 5), "the damaged take deleted")
        app.typeKey("z", modifierFlags: .command)

        // Assert: put back
        XCTAssertTrue(unreadable.appears(within: 5), "Edit › Undo puts the damaged take back")

        // Act: delete both, the missing one asking first
        delete.firstMatch.click()
        XCTAssertTrue(unreadable.disappears(within: 5), "the damaged take deleted")
        delete.firstMatch.click()

        // Assert: asked, saying every copy of the library stops listing it
        let confirm = Self.confirmingDelete(in: app)
        XCTAssertTrue(confirm.appears(within: 5), "asked first")
        let stopsListing =
            "PracticeKit stops listing it, here and in any other copy of your library."
        let everyCopy = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", stopsListing, stopsListing))
        XCTAssertTrue(everyCopy.firstMatch.exists, "it says no copy of the library lists it")

        // Act: Delete
        confirm.click()

        // Assert: gone
        XCTAssertTrue(missing.disappears(within: 5), "the missing take deleted")
    }

    /// On a drive with no Trash, as a network drive may be, Delete asks
    /// as Finder does, then deletes the take for good, with no Undo:
    /// `TakeDeletionTests` pins the order, and this the glue, the Trash
    /// looked for first (`AppTrash.isThere(for:)`).
    @MainActor
    func testATakeOnADriveWithNoTrashIsDeletedForGoodOnceAsked() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Unplayable"], hasNoTrash: true).launch()
        let unreadable = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "its recording can't be read",
                "its recording can't be read")
        ).firstMatch
        app.outlines["Songs"].staticTexts["Song Unplayable"].click()
        XCTAssertTrue(unreadable.appears(within: 10), "the damaged take said")

        // Act: Delete
        app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Delete the Take from")
        ).firstMatch.click()

        // Assert: asked as Finder asks
        let confirm = Self.confirmingDelete(in: app)
        XCTAssertTrue(confirm.appears(within: 5), "asked first")
        let immediately = app.staticTexts.matching(
            NSPredicate(
                format: "label ENDSWITH %@ OR value ENDSWITH %@",
                "will be deleted immediately. You can't undo this action.",
                "will be deleted immediately. You can't undo this action."))
        XCTAssertTrue(immediately.firstMatch.exists, "it says it can't be undone")

        // Act: Delete
        confirm.click()

        // Assert: gone, with nothing to undo
        XCTAssertTrue(unreadable.disappears(within: 5), "deleted for good")
        app.typeKey("z", modifierFlags: .command)
        XCTAssertTrue(unreadable.staysAway(for: 1), "Edit › Undo has nothing to put back")
    }

    /// The question's Delete: a SwiftUI alert's, which macOS doesn't give
    /// as a dialog, so found in the app as LibraryWindowUITests finds its
    /// alert's OK. A take's own Delete is named for its take.
    @MainActor
    private static func confirmingDelete(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Delete"].firstMatch
    }
}
