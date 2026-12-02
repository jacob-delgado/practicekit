import XCTest

extension XCUIApplication {
    /// Runs Apple's accessibility audit on the frontmost window.
    ///
    /// One issue is ignored: "Element has no description" on the group SwiftUI
    /// creates to host a window's content. It fills the whole window, the app
    /// cannot label it, and every SwiftUI window reports it. Anything else,
    /// including the same issue on any other element, fails the test.
    @MainActor
    func auditAccessibility() throws {
        let windowFrame = windows.firstMatch.frame
        try performAccessibilityAudit { issue in
            guard issue.auditType == .sufficientElementDescription,
                let element = issue.element
            else { return false }
            return element.elementType == .group && element.frame == windowFrame
        }
    }
}
