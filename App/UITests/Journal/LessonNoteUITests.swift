import XCTest

/// A lesson day's note, written on its day in the Journal under "How was
/// the lesson?" (docs/design.md, *Journal*).
final class LessonNoteUITests: UITestCase {
    /// Today marked a lesson day from the Session menu, its row opened
    /// from the calendar, and its note field: what a test starts from.
    private struct OpenLesson {
        let app: XCUIApplication
        let note: XCUIElement
    }

    @MainActor
    private func openTodaysLesson() -> OpenLesson {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "Today, \(Date.now.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
        XCTAssertTrue(today.appears(within: 10), "today is on the calendar")
        today.click()
        let note = app.textViews["Lesson notes"]
        XCTAssertTrue(note.appears(within: 5), "the lesson's note")
        return OpenLesson(app: app, note: note)
    }

    /// The note takes as many lines as it needs, Return starting the
    /// next, and is kept as it's typed: the page left and come back to,
    /// it's there, and its first line shows on the closed day. Along the
    /// way, the field takes no key until clicked, so the page keeps
    /// Space.
    @MainActor
    func testALessonsNoteIsKeptAsItIsTyped() throws {
        // Arrange
        let open = openTodaysLesson()
        let (app, note) = (open.app, open.note)
        app.typeKey(.space, modifierFlags: [])
        let tookNoKey = (note.value as? String)?.isEmpty == true

        // Act: two lines, then the page left and come back to
        note.click()
        app.typeText("Chorus at 80 BPM")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Intro riff")
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: its first line on the closed day, both lines in it
        XCTAssertTrue(tookNoKey, "the field took Space as the day opened")
        let firstLine = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Lesson notes: Chorus at 80 BPM",
                "Lesson notes: Chorus at 80 BPM")
        ).firstMatch
        XCTAssertTrue(firstLine.appears(within: 10), "the closed day shows its first line")
        app.buttons["Expand All"].click()
        XCTAssertTrue(
            note.satisfies(within: 5) {
                ($0.value as? String) == "Chorus at 80 BPM\nIntro riff"
            }, "both lines kept")
    }

    /// Unmarking a lesson day takes its rating and note with it; Edit ›
    /// Undo brings both back, and Edit › Redo unmarks it again.
    @MainActor
    func testUndoBringsBackAnUnmarkedLessonsNoteAndRedoUnmarksIt() throws {
        // Arrange
        let open = openTodaysLesson()
        let (app, note) = (open.app, open.note)
        note.click()
        app.typeText("Chorus at 80 BPM")
        app.radioButtons["Too Easy"].click()
        app.buttons["Unmark Lesson Day"].click()
        let noteWent = note.disappears(within: 5)

        // Act: Edit › Undo
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["undo:"].click()

        // Assert: the note and rating back
        XCTAssertTrue(noteWent, "unmarked, the note goes")
        XCTAssertTrue(
            note.satisfies(within: 5) { ($0.value as? String) == "Chorus at 80 BPM" },
            "the note is back")
        // The row's words, as a segment's isSelected stayed false on 27.3
        // with Too Easy drawn chosen (2026-12-29).
        let rated = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Lesson felt too easy.",
                "Lesson felt too easy.")
        ).firstMatch
        XCTAssertTrue(rated.appears(within: 5), "the rating is back")
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].exists, "the day is a lesson day")

        // Act: Edit › Redo
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["redo:"].click()

        // Assert: unmarked again
        XCTAssertTrue(note.disappears(within: 5), "the note goes again")
        XCTAssertTrue(app.buttons["Mark as Lesson Day"].appears(within: 5), "unmarked again")
    }
}
