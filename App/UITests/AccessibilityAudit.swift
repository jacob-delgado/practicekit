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
        // The sheet is read once: asking it about each issue's element in
        // turn took one query per element of the sheet, minutes on CI.
        let filter = AuditFilter(
            window: windows.firstMatch.frame,
            sidebar: outlines.firstMatch.exists ? outlines.firstMatch.frame : .null,
            sheet: sheets.firstMatch.exists ? try Self.identities(in: sheets.firstMatch) : nil,
            lowResolution: Self.screenScale() < 2,
            charts: descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'Chart: '"))
                .allElementsBoundByIndex.map(\.frame))
        try performAccessibilityAudit { try filter.ignores($0) }
    }

    /// The issues ``auditAccessibility()`` ignores, as its documentation
    /// lists them.
    private struct AuditFilter {
        let window: CGRect
        let sidebar: CGRect
        /// The sheet's elements, when one is up.
        let sheet: Set<Identity>?
        let lowResolution: Bool
        let charts: [CGRect]

        @MainActor
        func ignores(_ issue: XCUIAccessibilityAuditIssue) throws -> Bool {
            guard let element = issue.element else { return issue.auditType == .parentChild }
            // Checked before anything that queries the element: cheap.
            if issue.auditType == .contrast, lowResolution { return true }
            if let sheet, !sheet.contains(Identity(try element.snapshot())) { return true }
            // A tooltip the pointer left showing (it stays where the last test
            // put it) is the system's, and its text is the control's help.
            if element.elementType == .helpTag { return true }
            return isExpected(issue, on: element)
        }

        /// The chart marks, unlabeled layout groups, slider thumbs and
        /// unmeasurable contrast the app cannot change.
        @MainActor
        private func isExpected(
            _ issue: XCUIAccessibilityAuditIssue, on element: XCUIElement
        )
            -> Bool
        {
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
                return !window.contains(element.frame) || sidebar.contains(element.frame)
            default:
                return false
            }
        }
    }

    /// What tells an element of a sheet from one behind it: its type, frame
    /// and label.
    private struct Identity: Hashable {
        let type: XCUIElement.ElementType
        let frame: String
        let label: String

        init(_ snapshot: any XCUIElementSnapshot) {
            type = snapshot.elementType
            frame = "\(snapshot.frame)"
            label = snapshot.label
        }
    }

    /// Every element of `sheet`, read in one snapshot.
    @MainActor
    private static func identities(in sheet: XCUIElement) throws -> Set<Identity> {
        var found: Set<Identity> = []
        func add(_ snapshot: any XCUIElementSnapshot) {
            found.insert(Identity(snapshot))
            snapshot.children.forEach(add)
        }
        add(try sheet.snapshot())
        return found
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
