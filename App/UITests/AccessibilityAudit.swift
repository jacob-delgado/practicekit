import XCTest

extension XCUIApplication {
    /// Runs Apple's accessibility audit on the frontmost window, ignoring only
    /// what the app cannot change. Anything else fails the test.
    ///
    /// - "Element has no description" on a *disabled group*: the layout
    ///   containers SwiftUI creates for the window, the split view's columns
    ///   and the inspector. They are not interactive and have no label to give;
    ///   VoiceOver moves through their labeled children.
    /// - "Element has no description" on a slider's *value indicator*: the
    ///   thumb the system draws inside a slider that is itself labeled.
    /// - Contrast on an element not fully inside the window: text scrolled out
    ///   of view (lower rows of the mixer) is not drawn, so its contrast cannot
    ///   be measured.
    /// - Contrast inside the sidebar: its rows use the system's label colors on
    ///   the system's translucent sidebar material, so the measured contrast
    ///   depends on whichever window happens to be behind this one.
    @MainActor
    func auditAccessibility() throws {
        activate()
        waitForStillWindow()
        let window = windows.firstMatch.frame
        let sidebar = outlines.firstMatch.exists ? outlines.firstMatch.frame : .null
        try performAccessibilityAudit { issue in
            guard let element = issue.element else { return false }
            switch issue.auditType {
            case .sufficientElementDescription:
                switch element.elementType {
                case .group: return !element.isEnabled
                case .valueIndicator: return true
                default: return false
                }
            case .contrast:
                return !window.contains(element.frame) || sidebar.contains(element.frame)
            default:
                return false
            }
        }
    }

    /// Waits (up to five seconds) until two screenshots of the window a
    /// quarter-second apart match. The audit measures drawn pixels, and text
    /// caught mid-animation (an Inspector sliding open) fails contrast on
    /// slower machines like CI's.
    @MainActor
    private func waitForStillWindow() {
        let window = windows.firstMatch
        var previous = window.screenshot().pngRepresentation
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.25)
            let current = window.screenshot().pngRepresentation
            if current == previous { return }
            previous = current
        }
    }
}
