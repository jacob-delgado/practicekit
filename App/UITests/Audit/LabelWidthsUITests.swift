import XCTest

/// How the audit's filter reads the words of a text it judges in the
/// sidebar (``LabelWidths``): their widths in the system font, and where
/// a text, a row and its cell give them. The widths tell a row's icon
/// from a short first word of its label. The app isn't launched.
final class LabelWidthsUITests: UITestCase {
    /// A label's widths in the sidebar's font: its first word's, "A",
    /// about the width of an icon's column or less, and the whole's.
    func testALabelsWidthsAreMeasuredInTheSystemFont() {
        // Arrange
        let label = "A short start"

        // Act
        let widths = LabelWidths(of: label)

        // Assert
        XCTAssertEqual(widths.firstWord, 8.7, accuracy: 1.5, "the width of A at 13 points")
        XCTAssertGreaterThan(widths.whole, widths.firstWord * 5, "the whole label's")
    }

    /// The words of a text whose label is empty are its value's, as
    /// macOS gives a text's words as either: Today's row in the sidebar
    /// gives "Today" as its value.
    @MainActor
    func testATextsWordsAreItsValueWhereItsLabelIsEmpty() {
        // Arrange
        let text = ElementSnapshotDouble(.staticText, value: "A short start")

        // Act
        let widths = LabelWidths(ofTextIn: text)

        // Assert
        XCTAssertEqual(widths.firstWord, 8.7, accuracy: 1.5, "the width of A, from the value")
        XCTAssertGreaterThan(widths.whole, widths.firstWord * 5, "the whole value's")
    }

    /// The words of a row and of its cell, whose label and value are
    /// empty, are their text's, which gives them as its value: the audit
    /// fails a row and its cell as it fails their text, and the words
    /// tell its first word from an icon.
    @MainActor
    func testARowsWordsAreItsTexts() {
        // Arrange
        let text = ElementSnapshotDouble(.staticText, value: "A short start")
        let cell = ElementSnapshotDouble(.cell, children: [text])
        let row = ElementSnapshotDouble(.outlineRow, children: [cell])

        // Act
        let widths = LabelWidths(ofTextIn: row)

        // Assert
        XCTAssertEqual(widths, LabelWidths(of: "A short start"), "the row's words, its text's")
    }
}
