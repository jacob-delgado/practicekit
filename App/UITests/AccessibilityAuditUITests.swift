import XCTest

/// How the audit reads the element an issue names from XCTest's description
/// of it, which settles most issues without looking the element up, and
/// which display a window is measured on. The app isn't launched for
/// those: the description and the displays' frames are all there is to
/// read. And that the audit measures contrast at all, which takes one
/// launch.
final class AccessibilityAuditUITests: UITestCase {
    /// The audit fails a text too faint to read (`UITestFaintText`):
    /// contrast went unchecked on Retina screens while every audit passed,
    /// as the filter read their scale as 1 (found 2026-12-23). And it
    /// fails one in the bottom bar, outside the bar's display, the one
    /// part of the bar left out of contrast.
    @MainActor
    func testAFaintTextFailsTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], showsFaintText: true).launch()
        let words = "Text too faint to read"
        let inTheBar = "Text too faint to read, in the bar"
        XCTAssertTrue(app.staticTexts[words].appears(within: 10), "the faint text shown")
        XCTAssertTrue(
            app.groups["PlayerBar"].staticTexts[inTheBar].exists, "the faint text in the bar")
        let display = try app.displayOfFrontWindow()
        try XCTSkipIf(
            display.scale < 2,
            "The window is on \(display): contrast is measured on a Retina display only.")

        // Act
        let kept = try app.contrastIssuesKept()

        // Assert
        // A text's words are its label or its value, as macOS gives either.
        let failed = { (line: String) in
            kept.contains { issue in
                guard let text = issue.element else { return false }
                return text.label == line || text.value as? String == line
            }
        }
        let issues = kept.map(\.compactDescription)
        XCTAssertTrue(failed(words), "the audit fails the faint text; it kept \(issues)")
        XCTAssertTrue(
            failed(inTheBar),
            "the audit fails the faint text in the bar, outside its display; it kept \(issues)")
    }

    /// A Retina laptop, the main display, with a 1x monitor to its right
    /// and another above it, in AppKit's points.
    private let laptop = WindowDisplay(
        name: "Laptop", frame: CGRect(x: 0, y: 0, width: 1512, height: 982), scale: 2)
    private let beside = WindowDisplay(
        name: "Beside", frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080), scale: 1)
    private let above = WindowDisplay(
        name: "Above", frame: CGRect(x: 0, y: 982, width: 1920, height: 1080), scale: 1)

    func testAWindowIsMeasuredOnTheDisplayItIsOn() {
        // Arrange
        let displays = [laptop, beside, above]

        // Act
        let onLaptop = WindowDisplay.holding(
            CGRect(x: 100, y: 100, width: 800, height: 600), among: displays)
        let onBeside = WindowDisplay.holding(
            CGRect(x: 1700, y: 300, width: 800, height: 600), among: displays)
        let onAbove = WindowDisplay.holding(
            CGRect(x: 100, y: -900, width: 800, height: 600), among: displays)

        // Assert
        XCTAssertEqual(onLaptop, laptop, "the window on the laptop")
        XCTAssertEqual(onBeside, beside, "the window on the monitor beside it")
        XCTAssertEqual(onAbove, above, "the window on the monitor above it, XCTest's y below 0")
    }

    func testAWindowAcrossTwoDisplaysIsMeasuredOnTheOneMostOfItIsOn() {
        // Arrange: three quarters of the window on the monitor beside
        let window = CGRect(x: 1312, y: 100, width: 800, height: 600)

        // Act
        let display = WindowDisplay.holding(window, among: [laptop, beside])

        // Assert
        XCTAssertEqual(display, beside)
    }

    func testAWindowOnNoDisplayHasNoneToBeMeasuredOn() {
        // Act
        let display = WindowDisplay.holding(
            CGRect(x: 5000, y: 100, width: 800, height: 600), among: [laptop, beside])

        // Assert
        XCTAssertNil(display)
    }

    func testAQuotedDescriptionNamesTheTypeAndTheText() throws {
        // Act
        let element = try XCTUnwrap(AuditedElement(describedAs: "\"Song A\" StaticText"))

        // Assert
        XCTAssertEqual(element.type, .staticText)
        XCTAssertEqual(element.text, "Song A")
    }

    func testABareDescriptionNamesTheTypeAlone() throws {
        // Act
        let element = try XCTUnwrap(AuditedElement(describedAs: "Group"))

        // Assert
        XCTAssertEqual(element.type, .group)
        XCTAssertNil(element.text)
    }

    func testAQuoteInTheTextStaysInTheText() throws {
        // Act
        let element = try XCTUnwrap(AuditedElement(describedAs: "\"Say \"hi\"\" Button"))

        // Assert
        XCTAssertEqual(element.type, .button)
        XCTAssertEqual(element.text, "Say \"hi\"")
    }

    /// A menu is outside the windows the audit reads, so an issue on a menu
    /// item matching an ignorable element of a window by its text alone
    /// would be ignored unseen.
    func testAMenuItemIsLeftToBeLookedUp() {
        // Act & Assert
        XCTAssertNil(AuditedElement(describedAs: "\"Song A\" MenuItem"))
    }

    func testAnUnknownTypeIsLeftToBeLookedUp() {
        // Act & Assert
        XCTAssertNil(AuditedElement(describedAs: "\"Song A\" SomethingNew"))
        XCTAssertNil(AuditedElement(describedAs: "\"Song A\""))
    }
}
