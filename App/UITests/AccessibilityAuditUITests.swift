import XCTest

/// How the audit reads the element an issue names from XCTest's description
/// of it, which settles most issues without looking the element up. The app
/// isn't launched: the description is all there is to read.
final class AccessibilityAuditUITests: UITestCase {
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
