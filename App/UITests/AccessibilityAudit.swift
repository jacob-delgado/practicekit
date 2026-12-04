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
    /// - Anything behind a sheet: while a sheet is up, macOS dims the window
    ///   behind it and VoiceOver cannot reach it until the sheet closes, so
    ///   only the sheet is audited.
    /// - Any contrast issue on a 1x (non-Retina) screen, like CI's runner: small
    ///   black-on-white text antialiases to gray there and fails, so contrast is
    ///   enforced only when the suite runs on a Retina display.
    /// - "Unknown role" on a Swift Charts data point (inside an element
    ///   identified "Chart: …"): Apple's chart marks have no role the audit
    ///   knows, though VoiceOver reads them and plays the chart's audio
    ///   graph; each chart also lists its values as text.
    /// - "Parent/Child mismatch" with *no element*: while a text field is
    ///   being edited, AppKit's shared field editor (one system text view that
    ///   edits whichever field has focus) sits outside the app's view
    ///   hierarchy, and the audit cannot even name it. The Add a Person sheet
    ///   showed it with its text field and not without one. An issue naming a
    ///   real element is still a failure.
    @MainActor
    func auditAccessibility() throws {
        activate()
        waitForStillWindow()
        let window = windows.firstMatch.frame
        let sidebar = outlines.firstMatch.exists ? outlines.firstMatch.frame : .null
        let sheet = sheets.firstMatch.exists ? sheets.firstMatch : nil
        let lowResolution = Self.screenScale() < 2
        let charts = descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'Chart: '"))
            .allElementsBoundByIndex.map(\.frame)
        try performAccessibilityAudit { issue in
            guard let element = issue.element else { return issue.auditType == .parentChild }
            if let sheet, !Self.element(element, isIn: sheet) { return true }
            // A tooltip the pointer left showing (it stays where the last test
            // put it) is the system's, and its text is the control's help.
            if element.elementType == .helpTag { return true }
            if issue.compactDescription == "Unknown role",
                charts.contains(where: { $0.insetBy(dx: -1, dy: -1).contains(element.frame) })
            {
                return true
            }
            switch issue.auditType {
            case .sufficientElementDescription:
                switch element.elementType {
                case .group: return !element.isEnabled
                case .valueIndicator: return true
                default: return false
                }
            case .contrast:
                return lowResolution || !window.contains(element.frame)
                    || sidebar.contains(element.frame)

            default:
                return false
            }
        }
    }

    /// Whether `element` is part of `sheet`, by its type, frame and label.
    @MainActor
    private static func element(_ element: XCUIElement, isIn sheet: XCUIElement) -> Bool {
        sheet.descendants(matching: element.elementType).allElementsBoundByIndex.contains {
            $0.frame == element.frame && $0.label == element.label
        }
    }

    /// Pixels per point of the main screen: 1 on CI's runner, 2 on Retina.
    @MainActor
    private static func screenScale() -> Double {
        let image = XCUIScreen.main.screenshot().image
        guard let pixels = image.representations.first?.pixelsWide, image.size.width > 0 else {
            return 1
        }
        return Double(pixels) / image.size.width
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
