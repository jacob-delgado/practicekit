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

    /// Launches, marks today a lesson day, and opens it in the Journal;
    /// the month's read slow when `readsSlowly`.
    @MainActor
    private func openTodaysLesson(readsSlowly: Bool = false) -> OpenLesson {
        var library = FixtureLibrary(songs: ["Song A"])
        library.journalReadsSlowly = readsSlowly
        let app = library.launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = Self.todaysCell(in: app)
        XCTAssertTrue(today.appears(within: 10), "today is on the calendar")
        today.click()
        let note = app.textViews["Lesson notes"]
        XCTAssertTrue(note.appears(within: 5), "the lesson's note")
        return OpenLesson(app: app, note: note)
    }

    /// The note takes as many lines as it needs, Return starting the
    /// next, and is kept as it's typed: the app quit and opened again,
    /// it's there, and its first line shows on the closed day. Along the
    /// way, the field takes no key until clicked, so the page keeps
    /// Space, which leaves the lesson day marked. That last check can't
    /// fail with Keyboard navigation off, as here, where nothing focuses
    /// Unmark Lesson Day: that opening a day never puts the keyboard on
    /// it with Keyboard navigation on is a hand check.
    @MainActor
    func testALessonsNoteIsKeptAsItIsTyped() throws {
        // Arrange
        let open = openTodaysLesson()
        let (app, note) = (open.app, open.note)
        app.typeKey(.space, modifierFlags: [])
        let tookNoKey = (note.value as? String)?.isEmpty == true
        let stillMarked = app.buttons["Unmark Lesson Day"].exists

        // Act: two lines, then the app quit and opened on the Journal
        note.click()
        app.typeText("Chorus at 80 BPM")
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Intro riff")
        app.relaunch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: its first line on the closed day, both lines in it
        XCTAssertTrue(tookNoKey, "the field took Space as the day opened")
        XCTAssertTrue(stillMarked, "Space left the lesson day marked")
        let firstLine = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Lesson notes: Chorus at 80 BPM",
                "Lesson notes: Chorus at 80 BPM")
        ).firstMatch
        XCTAssertTrue(firstLine.appears(within: 10), "the closed day shows its first line")
        app.buttons["Expand All"].click()
        XCTAssertTrue(
            app.textViews["Lesson notes"].satisfies(within: 5) {
                ($0.value as? String) == "Chorus at 80 BPM\nIntro riff"
            }, "both lines kept")
    }

    /// Keys typed while the month is read again keep their place: a
    /// rating reads the month, which lands as more is typed, and the
    /// field never goes back to the words the read began with. Every
    /// key is saved, the app quit and opened again.
    @MainActor
    func testKeysTypedAsTheMonthIsReadAreKept() throws {
        // Arrange: reads of a second a part, a note begun
        let open = openTodaysLesson(readsSlowly: true)
        let (app, note) = (open.app, open.note)
        note.click()
        app.typeText("Chorus")

        // Act: a rating, which reads the month again, then keys as it's
        // read and after it lands
        app.radioButtons["Too Easy"].click()
        app.typeText(" at 80")
        let keptThroughTheRead = note.keeps(for: 6) {
            $0.exists && ($0.value as? String) == "Chorus at 80"
        }
        app.typeText(" BPM")
        app.relaunch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        app.buttons["Expand All"].click()

        // Assert
        XCTAssertTrue(keptThroughTheRead, "the field kept what was typed as the read landed")
        XCTAssertTrue(
            app.textViews["Lesson notes"].satisfies(within: 10) {
                ($0.value as? String) == "Chorus at 80 BPM"
            }, "every key saved")
    }

    /// Unmarking a lesson day with notes asks first, from its row, the
    /// calendar's Control-click menu and the Session menu, on the
    /// Journal and on Today: Return is Cancel, which keeps it; Unmark
    /// unmarks it, its note with it.
    @MainActor
    func testUnmarkingALessonWithNotesAsksFirst() throws {
        // Arrange
        let open = openTodaysLesson()
        let (app, note) = (open.app, open.note)
        note.click()
        app.typeText("Chorus at 80 BPM")
        let question = app.staticTexts["Unmark today as a lesson day?"]

        // Act: its row's Unmark Lesson Day, then Return
        app.buttons["Unmark Lesson Day"].click()
        let askedOnTheRow = question.appears(within: 5)
        let saysWhatGoes = app.staticTexts["Its lesson notes will be deleted."].exists
        try app.auditAccessibility()
        app.typeKey(.return, modifierFlags: [])

        // Assert: asked, and Return kept it
        XCTAssertTrue(askedOnTheRow, "the row's Unmark asks, naming the day")
        XCTAssertTrue(saysWhatGoes, "it says the lesson notes go")
        XCTAssertTrue(question.disappears(within: 5), "Return answers")
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].exists, "still a lesson day")
        XCTAssertEqual(note.value as? String, "Chorus at 80 BPM", "its note kept")

        // Act: the calendar's Control-click menu, then Cancel
        Self.todaysCell(in: app).rightClick()
        app.menuItems["Unmark Lesson Day"].click()
        let askedByTheCalendar = question.appears(within: 5)
        app.buttons["Cancel"].click()

        // Assert
        XCTAssertTrue(askedByTheCalendar, "the calendar's menu asks")
        XCTAssertTrue(question.disappears(within: 5), "Cancel answers")

        // Act: Session › Unmark Today as a Lesson Day on Today, then
        // Unmark
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Unmark Today as a Lesson Day"].click()
        let askedOnToday = question.appears(within: 5)
        app.buttons["Unmark"].click()

        // Assert: unmarked, its note gone with it
        XCTAssertTrue(askedOnToday, "the Session menu asks on Today")
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(
            app.menuItems["Mark Today as a Lesson Day"].appears(within: 5), "unmarked")
        app.typeKey(.escape, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(Self.todaysCell(in: app).appears(within: 10), "the calendar shows")
        XCTAssertFalse(app.textViews["Lesson notes"].exists, "its note is gone")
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
        XCTAssertTrue(
            app.staticTexts["Its rating and lesson notes will be deleted."].appears(within: 5),
            "asked, naming the rating too")
        app.buttons["Unmark"].click()
        let noteWent = note.disappears(within: 5)

        // Act: Edit › Undo
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["undo:"].click()

        // Assert: the note and rating back
        XCTAssertTrue(noteWent, "unmarked, the note goes")
        XCTAssertTrue(
            note.satisfies(within: 5) { ($0.value as? String) == "Chorus at 80 BPM" },
            "the note is back")
        let rated = Self.rating("Lesson felt too easy.", in: app)
        XCTAssertTrue(rated.appears(within: 5), "the rating is back")
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].exists, "the day is a lesson day")

        // Act: Edit › Redo
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["redo:"].click()

        // Assert: unmarked again, asking nothing
        XCTAssertTrue(note.disappears(within: 5), "the note goes again")
        XCTAssertTrue(app.buttons["Mark as Lesson Day"].appears(within: 5), "unmarked again")
        XCTAssertFalse(
            app.staticTexts["Unmark today as a lesson day?"].exists, "Redo asks nothing")
    }

    /// Edit › Undo Mark Lesson Day leaves a lesson rated since as it is,
    /// as unmarking it would delete the rating unasked.
    @MainActor
    func testUndoMarkLeavesALessonRatedSince() throws {
        // Arrange: today unmarked and marked again on its row, then rated
        let app = openTodaysLesson().app
        app.buttons["Unmark Lesson Day"].click()
        let mark = app.buttons["Mark as Lesson Day"]
        XCTAssertTrue(mark.appears(within: 5), "unmarked")
        mark.click()
        let tooHard = app.radioButtons["Too Hard"]
        XCTAssertTrue(tooHard.appears(within: 5), "marked again")
        tooHard.click()
        let rated = Self.rating("Lesson felt too hard.", in: app)
        XCTAssertTrue(rated.appears(within: 5), "rated")

        // Act
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["undo:"].click()

        // Assert: still a lesson day, rated
        XCTAssertTrue(mark.staysAway(for: 2), "still a lesson day")
        XCTAssertTrue(rated.exists, "its rating kept")
    }

    /// Edit › Redo Unmark Lesson Day leaves a lesson rated again since
    /// Undo put it back as it is, as unmarking it would delete the new
    /// rating unasked.
    @MainActor
    func testRedoUnmarkLeavesALessonRatedAgainSinceUndo() throws {
        // Arrange: rated, unmarked, put back by Undo, then rated again
        let app = openTodaysLesson().app
        app.radioButtons["Too Easy"].click()
        app.buttons["Unmark Lesson Day"].click()
        let mark = app.buttons["Mark as Lesson Day"]
        XCTAssertTrue(mark.appears(within: 5), "unmarked")
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["undo:"].click()
        let tooHard = app.radioButtons["Too Hard"]
        XCTAssertTrue(tooHard.appears(within: 5), "put back")
        tooHard.click()
        let rated = Self.rating("Lesson felt too hard.", in: app)
        XCTAssertTrue(rated.appears(within: 5), "rated again")

        // Act
        app.menuBars.menuBarItems["Edit"].click()
        app.menuItems["redo:"].click()

        // Assert: still a lesson day, with its new rating
        XCTAssertTrue(mark.staysAway(for: 2), "still a lesson day")
        XCTAssertTrue(rated.exists, "its new rating kept")
    }

    /// The lesson's rating in its row's words, `words`: a segment's
    /// isSelected stayed false on 27.3 with Too Easy drawn chosen
    /// (2026-12-29).
    @MainActor
    private static func rating(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
    }

    /// The calendar's cell for today.
    @MainActor
    private static func todaysCell(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "Today, \(Date.now.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
    }
}
