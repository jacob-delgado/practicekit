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
    /// - Anything on a tooltip: one the pointer left showing (it stays where
    ///   the last test put it) is the system's, and its text is the control's
    ///   help.
    ///
    /// A running session is paused for the audit and resumed after it: its
    /// clocks change every second, and an element that changed after the
    /// audit flagged it can no longer be found to check the issue against.
    @MainActor
    func auditAccessibility() throws {
        activate()
        let pausedHere = pauseSession()
        defer { if pausedHere { toggleSessionPause(awaiting: "Pause Session") } }
        waitForStillWindow()
        // The windows are read once, and each issue judged against the
        // read: looking up each issue's element took a query of its own,
        // about twenty an audit, and asking a sheet about each of its
        // elements took minutes on CI. Not the app, whose menus took longer
        // to read than the windows.
        let filter = AuditFilter(
            windows: try windows.allElementsBoundByIndex.map { try $0.snapshot() },
            lowResolution: Self.screenScale < 2)
        try performAccessibilityAudit { try filter.ignores($0) }
    }

    /// The issues ``auditAccessibility()`` ignores, as its documentation
    /// lists them.
    private struct AuditFilter {
        /// An element of a window as read, and whether a sheet holds it.
        private struct Read {
            let element: any XCUIElementSnapshot
            let isOnSheet: Bool
            /// Every text an element's description could name it by.
            let texts: Set<String>
        }

        private let window: CGRect
        private let sidebar: CGRect
        /// The sheet's elements, when one is up.
        private let sheet: Set<Identity>?
        private let lowResolution: Bool
        private let charts: [CGRect]
        private let elements: [Read]

        /// The filter for `windows`, read front to back.
        @MainActor
        init(windows: [any XCUIElementSnapshot], lowResolution: Bool) {
            var elements: [Read] = []
            func add(_ element: any XCUIElementSnapshot, isOnSheet: Bool) {
                let isOnSheet = isOnSheet || element.elementType == .sheet
                let texts =
                    [element.label, element.title, element.identifier]
                    + [element.value.map { "\($0)" }, element.placeholderValue].compactMap { $0 }
                elements.append(
                    Read(
                        element: element, isOnSheet: isOnSheet,
                        texts: Set(texts.filter { !$0.isEmpty })))
                element.children.forEach { add($0, isOnSheet: isOnSheet) }
            }
            for window in windows { add(window, isOnSheet: false) }
            window = windows.first?.frame ?? .null
            sidebar = elements.first { $0.element.elementType == .outline }?.element.frame ?? .null
            let onSheet = elements.filter(\.isOnSheet)
            sheet = onSheet.isEmpty ? nil : Set(onSheet.map { Identity($0.element) })
            self.lowResolution = lowResolution
            charts = elements.map(\.element).filter { $0.identifier.hasPrefix("Chart: ") }.map(
                \.frame)
            self.elements = elements
        }

        @MainActor
        func ignores(_ issue: XCUIAccessibilityAuditIssue) throws -> Bool {
            guard let element = issue.element else { return issue.auditType == .parentChild }
            // Checked before anything that queries the element: cheap.
            if issue.auditType == .contrast, lowResolution { return true }
            // Settled by the read when every element of it the issue could
            // name is one to ignore: an element's description is known
            // without looking the element up, as a property of it is not.
            let named = elements(describedAs: element.description)
            if !named.isEmpty,
                named.allSatisfy({ ignores(issue, on: $0.element, isOnSheet: $0.isOnSheet) })
            {
                return true
            }
            // Otherwise read once. Each property of an element looks it up
            // again, and a look-up that misses fails the test by taking a
            // screenshot, which hung on CI's runner for half an hour.
            let snapshot: any XCUIElementSnapshot
            do {
                snapshot = try element.snapshot()
            } catch {
                throw AuditFailure.elementChanged(issue.compactDescription)
            }
            let ignored = ignores(
                issue, on: snapshot, isOnSheet: sheet?.contains(Identity(snapshot)) ?? false)
            if !ignored { Self.name(issue, on: snapshot) }
            return ignored
        }

        /// The elements of the read an element XCTest describes as
        /// `description` could be: of its type, and holding its text, or
        /// with no identifier or label when it names none. None, so the
        /// element is looked up, for a type ``AuditedElement`` doesn't know,
        /// a menu item's among them: a menu is outside the windows read.
        @MainActor
        private func elements(describedAs description: String) -> [Read] {
            guard let described = AuditedElement(describedAs: description) else { return [] }
            return elements.filter { read in
                guard read.element.elementType == described.type else { return false }
                guard let text = described.text else {
                    return read.element.label.isEmpty && read.element.identifier.isEmpty
                }
                return read.texts.contains(text)
            }
        }

        /// Whether `issue` is to be ignored on `element`.
        @MainActor
        private func ignores(
            _ issue: XCUIAccessibilityAuditIssue, on element: any XCUIElementSnapshot,
            isOnSheet: Bool
        ) -> Bool {
            if sheet != nil, !isOnSheet { return true }
            // A tooltip the pointer left showing (it stays where the last test
            // put it) is the system's, and its text is the control's help.
            if element.elementType == .helpTag { return true }
            return isExpected(issue, on: element)
        }

        /// Names the element of an issue that fails the test, as text in the
        /// results: the audit's own report shows it only in a screenshot.
        @MainActor
        private static func name(
            _ issue: XCUIAccessibilityAuditIssue, on element: any XCUIElementSnapshot
        ) {
            XCTContext.runActivity(
                named: "Audit issue \"\(issue.compactDescription)\" on element type "
                    + "\(element.elementType.rawValue), label \"\(element.label)\", identifier "
                    + "\"\(element.identifier)\", value \"\(element.value ?? "")\", at \(element.frame)"
            ) { _ in }
        }

        /// The chart marks, unlabeled layout groups, slider thumbs and
        /// unmeasurable contrast the app cannot change.
        @MainActor
        private func isExpected(
            _ issue: XCUIAccessibilityAuditIssue, on element: any XCUIElementSnapshot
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

    /// Why an audit could not be judged.
    private enum AuditFailure: Error, CustomStringConvertible {
        /// The element an issue named changed or went before it could be read.
        case elementChanged(String)

        var description: String {
            switch self {
            case .elementChanged(let issue):
                "The element flagged \"\(issue)\" changed before it could be checked: "
                    + "hold the screen still (pause, stop or step) before the audit."
            }
        }
    }

    /// Pauses a running session, so its clocks hold still; returns whether it
    /// did. ⌥⌘P, the menu's shortcut, as the bar's button may be covered.
    @MainActor
    private func pauseSession() -> Bool {
        guard buttons["Pause Session"].exists else { return false }
        toggleSessionPause(awaiting: "Resume Session")
        return true
    }

    /// Presses ⌥⌘P and waits (up to five seconds) for the bar's button to
    /// read `label`.
    @MainActor
    private func toggleSessionPause(awaiting label: String) {
        typeKey("p", modifierFlags: [.command, .option])
        _ = buttons[label].appears(within: 5)
    }

    /// What tells an element of a sheet from one behind it: its type, frame
    /// and label.
    private struct Identity: Hashable {
        let type: XCUIElement.ElementType
        let frame: String
        let label: String

        @MainActor
        init(_ snapshot: any XCUIElementSnapshot) {
            type = snapshot.elementType
            frame = "\(snapshot.frame)"
            label = snapshot.label
        }
    }

    /// Pixels per point of the main screen: 1 on CI's runner, 2 on Retina.
    /// Read once a run, from a picture of the whole screen.
    @MainActor
    private static let screenScale: Double = {
        let image = XCUIScreen.main.screenshot().image
        guard let pixels = image.representations.first?.pixelsWide, image.size.width > 0 else {
            return 1
        }
        return Double(pixels) / image.size.width
    }()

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

/// An element as XCTest describes it, by its type and its first text (the
/// identifier before the label), as `"Song A" StaticText`, or by its type
/// alone when it has no text, as `Group`. The description is known without
/// looking the element up, as a property of it is not.
struct AuditedElement: Equatable {
    let type: XCUIElement.ElementType
    let text: String?

    /// The types the app's windows show, by the name a description gives
    /// them. Not a menu's items, which are outside the windows: an issue
    /// on one is always looked up.
    private static let types: [String: XCUIElement.ElementType] = [
        "Button": .button, "Cell": .cell, "CheckBox": .checkBox, "Group": .group,
        "Image": .image, "Link": .link, "MenuButton": .menuButton, "Other": .other,
        "Outline": .outline, "OutlineRow": .outlineRow, "PopUpButton": .popUpButton,
        "RadioButton": .radioButton, "RadioGroup": .radioGroup, "ScrollView": .scrollView,
        "Sheet": .sheet, "Slider": .slider, "StaticText": .staticText, "Switch": .switch,
        "Table": .table, "TextField": .textField, "TextView": .textView, "Toolbar": .toolbar,
        "ValueIndicator": .valueIndicator, "Window": .window,
    ]

    /// The element `description` describes, or nil when it names a type
    /// not among ``types``, or isn't in the form above.
    init?(describedAs description: String) {
        var typeName = description
        var text: String?
        if description.hasPrefix("\"") {
            guard let end = description.range(of: "\" ", options: .backwards) else { return nil }
            text = String(
                description[description.index(after: description.startIndex)..<end.lowerBound])
            typeName = String(description[end.upperBound...])
        }
        guard let type = Self.types[typeName] else { return nil }
        self.type = type
        self.text = text
    }
}
