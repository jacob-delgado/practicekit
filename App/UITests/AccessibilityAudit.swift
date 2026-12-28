import AppKit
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
    /// - Contrast on an element not drawn whole, as the audit measures what
    ///   the screen shows: cut off by the window or a scroll view around it
    ///   (a list's rows scrolled out of view, a page's text running on
    ///   under the bottom bar), or covered by what is drawn over it (the
    ///   bottom bar, a popover, a menu, a window in front). Decided by
    ///   geometry alone, the element's frame against what shows it and
    ///   what covers it, never by the element's type, its words or the
    ///   screen it's on.
    /// - Contrast on the system's translucent materials, where it depends on
    ///   whatever is behind the window: inside the sidebar, whose rows use the
    ///   system's label colors; and in a popover's own window, an alert's
    ///   sheet (which AppKit describes as "alert") and the inspector column
    ///   (its content identified "Inspector"), where the audit failed text
    ///   that reads well in the window's picture: the chords popover's
    ///   heading at 7.2:1, an alert's message at 7.8:1 and the mixer's
    ///   footer at 12.5:1 (2026-12-24). An opaque background behind the
    ///   heading and the footer, tried for the check, made the audit pass
    ///   them. So in the bottom bar's display (identified "BarDisplay"),
    ///   on the bar's material: the audit failed it while the strip there
    ///   was hollow or short, its words at 10.1:1 and the strip at 5.7:1
    ///   as drawn (2026-12-25), where the material's dither held more
    ///   pixels than either, and passed every one of those states over an
    ///   opaque ground. Not the rest of the bar, whose buttons and words
    ///   passed in every run on the same material. And a window's title,
    ///   which AppKit draws in the title bar, on its material, in the
    ///   system's own gray: the audit failed Settings' "General" and
    ///   "Pedals" every time and passed "Library", "People" and
    ///   "Advanced" every time (2026-12-27), each title 5.9:1 on the same
    ///   dithered ground as drawn, and passed every one of them three days
    ///   before. Decided by where the element sits, never by its words.
    /// - Contrast on a text whose frame's top is off a whole point down
    ///   the screen, where the audit misjudges it, when the window's
    ///   picture draws it at 4.5:1 or more (``WindowPicture``, which says
    ///   what was found). A text drawn too faint there is still a failure;
    ///   on a whole point, the audit's verdict stands. A scrolled page and
    ///   the layout above it place a text, so no view keeps every text on
    ///   whole points.
    /// - Anything behind a sheet: while a sheet is up, macOS dims the window
    ///   behind it and VoiceOver cannot reach it until the sheet closes, so
    ///   only the sheet is audited.
    /// - Any contrast issue on a 1x (non-Retina) screen, like CI's runner: small
    ///   black-on-white text antialiases to gray there and fails, so contrast is
    ///   enforced only when the suite runs on a Retina display.
    /// - "Unknown role" on a Swift Charts data point (inside an element
    ///   identified "Chart: …"): Apple's chart marks have no role the audit
    ///   knows, though VoiceOver reads them and plays the chart's audio
    ///   graph; each chart also lists its values as text. Inside means in
    ///   the chart's elements, not its frame: Swift Charts reads a long
    ///   chart out a week at a time, and on a Sunday it reads out the whole
    ///   week, running six days past the chart's edge.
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
    ///
    /// The audit fails at once when the scale it reads from the window
    /// isn't the display's: a Retina screen once read 1x, and every audit
    /// passed with contrast unmeasured.
    @MainActor
    func auditAccessibility() throws {
        try withAuditFilter { filter in try performAccessibilityAudit { try filter.ignores($0) } }
    }

    /// The contrast issues the audit finds that ``auditAccessibility()``
    /// keeps, without failing the test for them: for the test that
    /// contrast is measured at all (`AccessibilityAuditUITests`).
    @MainActor
    func contrastIssuesKept() throws -> [XCUIAccessibilityAuditIssue] {
        var kept: [XCUIAccessibilityAuditIssue] = []
        try withAuditFilter { filter in
            try performAccessibilityAudit(for: .contrast) { issue in
                if try !filter.ignores(issue) { kept.append(issue) }
                return true
            }
        }
        return kept
    }

    /// Holds the window still for an audit, and runs `audit` with the
    /// filter that judges its issues.
    @MainActor
    private func withAuditFilter(_ audit: (AuditFilter) throws -> Void) throws {
        activate()
        let pausedHere = pauseSession()
        defer { if pausedHere { toggleSessionPause(awaiting: "Pause Session") } }
        let picture = pictureOfStillWindow()
        let scale = try scale(of: picture)
        let front = windows.firstMatch.frame
        // The windows are read once, and each issue judged against the
        // read: looking up each issue's element took a query of its own,
        // about twenty an audit, and asking a sheet about each of its
        // elements took minutes on CI. Not the app, whose menus took longer
        // to read than the windows.
        let filter = AuditFilter(
            windows: try windows.allElementsBoundByIndex.map { try $0.snapshot() },
            lowResolution: scale < 2,
            picture: { WindowPicture(png: picture, window: front, scale: scale) })
        try audit(filter)
    }

    /// The issues ``auditAccessibility()`` ignores, as its documentation
    /// lists them.
    private struct AuditFilter {
        /// An element of a window as read, and whether a sheet or a chart
        /// holds it.
        private struct Read {
            let element: any XCUIElementSnapshot
            let isOnSheet: Bool
            let isInChart: Bool
            /// Every text an element's description could name it by.
            let texts: Set<String>

            @MainActor
            init(_ element: any XCUIElementSnapshot, isOnSheet: Bool, isInChart: Bool) {
                self.element = element
                self.isOnSheet = isOnSheet
                self.isInChart = isInChart
                let texts =
                    [element.label, element.title, element.identifier]
                    + [element.value.map { "\($0)" }, element.placeholderValue].compactMap { $0 }
                self.texts = Set(texts.filter { !$0.isEmpty })
            }
        }

        private let window: CGRect
        private let sidebar: CGRect
        /// The elements not drawn whole, whose contrast can't be measured.
        private let undrawn: Set<Identity>
        /// The elements on a translucent material of the system's other than
        /// the sidebar's.
        private let onMaterial: Set<Identity>
        /// The sheet's elements, when one is up.
        private let sheet: Set<Identity>?
        private let lowResolution: Bool
        /// The front window as drawn, to measure a text the audit misjudges,
        /// read only for one: reading it takes a quarter of a second.
        private let picture: () -> WindowPicture?
        /// The charts' elements.
        private let charts: Set<Identity>
        private let elements: [Read]

        /// The filter for `windows`, read front to back, the first of them
        /// drawn as `picture`.
        @MainActor
        init(
            windows: [any XCUIElementSnapshot], lowResolution: Bool,
            picture: @escaping () -> WindowPicture?
        ) {
            var elements: [Read] = []
            func add(_ element: any XCUIElementSnapshot, isOnSheet: Bool, isInChart: Bool) {
                let isOnSheet = isOnSheet || element.elementType == .sheet
                let isInChart = isInChart || element.identifier.hasPrefix("Chart: ")
                elements.append(Read(element, isOnSheet: isOnSheet, isInChart: isInChart))
                element.children.forEach { add($0, isOnSheet: isOnSheet, isInChart: isInChart) }
            }
            for window in windows { add(window, isOnSheet: false, isInChart: false) }
            window = windows.first?.frame ?? .null
            sidebar = elements.first { $0.element.elementType == .outline }?.element.frame ?? .null
            undrawn = Placement.undrawn(in: windows)
            onMaterial = Self.onSystemMaterial(in: windows)
            let onSheet = elements.filter(\.isOnSheet)
            sheet = onSheet.isEmpty ? nil : Set(onSheet.map { Identity($0.element) })
            self.lowResolution = lowResolution
            self.picture = picture
            charts = Set(elements.filter(\.isInChart).map { Identity($0.element) })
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
            if !named.isEmpty, named.allSatisfy({ ignores(issue, on: $0) }) {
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
                issue,
                on: Read(
                    snapshot, isOnSheet: sheet?.contains(Identity(snapshot)) ?? false,
                    isInChart: charts.contains(Identity(snapshot))))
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

        /// Whether `issue` is to be ignored on the element `read`.
        @MainActor
        private func ignores(_ issue: XCUIAccessibilityAuditIssue, on read: Read) -> Bool {
            if sheet != nil, !read.isOnSheet { return true }
            // A tooltip the pointer left showing (it stays where the last test
            // put it) is the system's, and its text is the control's help.
            if read.element.elementType == .helpTag { return true }
            return isExpected(issue, on: read)
        }

        /// The inspector column's content and the bottom bar's display, as
        /// the app identifies them.
        private static let inspector = "Inspector"
        private static let barDisplay = "BarDisplay"

        /// Whether `element` is a place the system draws on a translucent
        /// material: a popover's own window, an alert's sheet, the inspector,
        /// the bottom bar's display.
        @MainActor
        private static func isOnMaterial(_ element: any XCUIElementSnapshot) -> Bool {
            switch element.elementType {
            case .popover: true
            case .sheet: element.label == "alert"
            default: [inspector, barDisplay].contains(element.identifier)
            }
        }

        /// The elements of `windows` inside a place the system draws on a
        /// translucent material, the place's own among them, and each
        /// window's title, on its title bar's.
        @MainActor
        private static func onSystemMaterial(
            in windows: [any XCUIElementSnapshot]
        ) -> Set<Identity> {
            var found: Set<Identity> = []
            func visit(_ element: any XCUIElementSnapshot, onMaterial: Bool) {
                let onMaterial = onMaterial || isOnMaterial(element)
                if onMaterial { found.insert(Identity(element)) }
                element.children.forEach { visit($0, onMaterial: onMaterial) }
            }
            windows.forEach { visit($0, onMaterial: false) }
            for window in windows { found.formUnion(titles(of: window).map(Identity.init)) }
            return found
        }

        /// The title AppKit draws in `window`'s title bar: a text of the
        /// window's own, level with its close button (``WindowTitle``).
        @MainActor
        private static func titles(
            of window: any XCUIElementSnapshot
        ) -> [any XCUIElementSnapshot] {
            let buttons = window.children.filter { $0.identifier == XCUIIdentifierCloseWindow }
            guard let close = buttons.first?.frame else { return [] }
            return window.children.filter {
                WindowTitle.isTitle($0.elementType, framed: $0.frame, besideClose: close)
            }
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

        /// Whether `element` is a text off a whole point, whose contrast the
        /// audit misjudges, that the window's picture draws readably.
        @MainActor
        private func isMisjudgedText(_ element: any XCUIElementSnapshot) -> Bool {
            guard element.elementType == .staticText, WindowPicture.misjudges(element.frame) else {
                return false
            }
            return picture()?.readsWell(element.frame) == true
        }

        /// The chart marks, unlabeled layout groups, slider thumbs and
        /// unmeasurable contrast the app cannot change.
        @MainActor
        private func isExpected(_ issue: XCUIAccessibilityAuditIssue, on read: Read) -> Bool {
            if issue.compactDescription == "Unknown role", read.isInChart { return true }
            let element = read.element
            switch issue.auditType {
            case .sufficientElementDescription:
                switch element.elementType {
                case .group: return !element.isEnabled
                case .valueIndicator: return true
                default: return false
                }
            case .contrast:
                let identity = Identity(element)
                return undrawn.contains(identity) || onMaterial.contains(identity)
                    || !window.contains(element.frame) || sidebar.contains(element.frame)
                    || isMisjudgedText(element)
            default:
                return false
            }
        }
    }

    /// Where an element of a window is drawn: the part of the screen its
    /// window and the scroll views around it show, and the overlay drawn
    /// over the window (the bottom bar, a popover, a menu) it is part of.
    private struct Placement {
        /// Its window's place, front to back.
        var window: Int
        var shown = CGRect.infinite
        var overlay: CGRect?

        /// The bottom bar, which a page's scroll view runs on under.
        private static let bar = "PlayerBar"

        /// The placement of `element`, a child of an element placed here.
        @MainActor
        func placing(_ element: any XCUIElementSnapshot) -> Placement {
            var placed = self
            switch element.elementType {
            case .window, .scrollView: placed.shown = shown.intersection(element.frame)
            case .popover, .menu: placed.overlay = element.frame
            default: if element.identifier == Self.bar { placed.overlay = element.frame }
            }
            return placed
        }

        /// The elements of `windows`, read front to back, that aren't
        /// drawn whole: cut off by what shows them, or under an overlay
        /// they aren't part of, or under a window in front of theirs.
        @MainActor
        static func undrawn(in windows: [any XCUIElementSnapshot]) -> Set<Identity> {
            var placed: [(element: any XCUIElementSnapshot, placement: Placement)] = []
            func place(_ element: any XCUIElementSnapshot, in parent: Placement) {
                let placement = parent.placing(element)
                placed.append((element, placement))
                element.children.forEach { place($0, in: placement) }
            }
            for (index, window) in windows.enumerated() {
                place(window, in: Placement(window: index))
            }
            let overlays = placed.compactMap(\.placement.overlay)
            let fronts = windows.map(\.frame)
            func covers(_ over: CGRect, _ frame: CGRect) -> Bool {
                let overlap = over.intersection(frame)
                return overlap.width > 0 && overlap.height > 0
            }
            let undrawn = placed.filter { element, placement in
                let frame = element.frame
                return !placement.shown.contains(frame)
                    || overlays.contains { $0 != placement.overlay && covers($0, frame) }
                    || fronts.prefix(placement.window).contains { covers($0, frame) }
            }
            return Set(undrawn.map { Identity($0.element) })
        }
    }

    /// Why an audit could not be judged.
    private enum AuditFailure: Error, CustomStringConvertible {
        /// The element an issue named changed or went before it could be read.
        case elementChanged(String)
        /// The scale read from the window's picture isn't its display's.
        case scaleMisread(read: Double, display: WindowDisplay)
        /// No display AppKit lists holds the window.
        case noDisplay(window: CGRect, displays: [WindowDisplay])

        var description: String {
            switch self {
            case .elementChanged(let issue):
                "The element flagged \"\(issue)\" changed before it could be checked: "
                    + "hold the screen still (pause, stop or step) before the audit."
            case .scaleMisread(let read, let display):
                "The audit read the window at \(read)x, but it is on \(display), so contrast "
                    + "would be judged at the wrong scale or not at all: fix "
                    + "pixelsPerPoint(in:) in AccessibilityAudit.swift."
            case .noDisplay(let window, let displays):
                "No display holds the window at \(window) (the displays: "
                    + "\(displays.map(\.description).joined(separator: "; "))), so the scale "
                    + "to judge its contrast at can't be told."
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

    /// What tells an element of the windows read from another: its type,
    /// frame and label.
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

    /// The scale `picture` of the window was read at, checked against the
    /// display the window is on: a wrong reading judges contrast at the
    /// wrong scale, or not at all, as when a Retina screen read 1 and
    /// every audit passed unmeasured. A window on a 1x display beside a
    /// Retina one is read at 1x, and contrast isn't measured there.
    @MainActor
    private func scale(of picture: Data) throws -> Double {
        let read = pixelsPerPoint(in: picture)
        let display = try displayOfFrontWindow()
        guard read == display.scale else {
            throw AuditFailure.scaleMisread(read: read, display: display)
        }
        return read
    }

    /// The display the front window is on, as AppKit tells the test
    /// runner of its screens.
    @MainActor
    func displayOfFrontWindow() throws -> WindowDisplay {
        let window = windows.firstMatch.frame
        let displays = NSScreen.screens.map(WindowDisplay.init)
        guard let display = WindowDisplay.holding(window, among: displays) else {
            throw AuditFailure.noDisplay(window: window, displays: displays)
        }
        return display
    }

    /// Pixels per point where the window is drawn, 1 on CI's runner and 2
    /// on Retina: the pixels of `picture`, the window's, against the points
    /// of its frame. Not the size of the picture's image, which macOS 27.3
    /// gives in pixels too: that read 1 on Retina, and the filter dropped
    /// every contrast issue everywhere (found 2026-12-23).
    @MainActor
    private func pixelsPerPoint(in picture: Data) -> Double {
        let points = windows.firstMatch.frame.width
        guard let pixels = NSBitmapImageRep(data: picture)?.pixelsWide, points > 0 else {
            return 1
        }
        return (Double(pixels) / points).rounded()
    }

    /// Waits (up to five seconds) until two pictures of the window a
    /// quarter-second apart match, and returns the last, as PNG. The audit
    /// measures drawn pixels, and text caught mid-animation (an Inspector
    /// sliding open) fails contrast on slower machines like CI's.
    @MainActor
    private func pictureOfStillWindow() -> Data {
        let window = windows.firstMatch
        var previous = window.screenshot().pngRepresentation
        for _ in 0..<20 {
            Thread.sleep(forTimeInterval: 0.25)
            let current = window.screenshot().pngRepresentation
            if current == previous { return current }
            previous = current
        }
        return previous
    }
}

/// A display, as AppKit tells the test runner of it: its name and the
/// scale it draws at, 1 or 2.
struct WindowDisplay: CustomStringConvertible, Equatable {
    let name: String
    /// Where it is, in AppKit's points, which start at the main display's
    /// bottom left.
    let frame: CGRect
    let scale: Double

    init(name: String, frame: CGRect, scale: Double) {
        self.name = name
        self.frame = frame
        self.scale = scale
    }

    @MainActor
    init(_ screen: NSScreen) {
        self.init(
            name: screen.localizedName, frame: screen.frame,
            scale: Double(screen.backingScaleFactor))
    }

    var description: String { "\(name), which draws at \(scale)x" }

    /// The one of `displays`, the main display first, that holds most of
    /// `window`, a frame in XCTest's points, which start at the main
    /// display's top left: AppKit gives a window the screen it's most on.
    /// None when no display holds any of it.
    static func holding(_ window: CGRect, among displays: [WindowDisplay]) -> WindowDisplay? {
        let top = displays.first?.frame.maxY ?? 0
        let flipped = CGRect(
            x: window.minX, y: top - window.maxY, width: window.width, height: window.height)
        let area = { (display: WindowDisplay) in
            let overlap = display.frame.intersection(flipped)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        guard let most = displays.max(by: { area($0) < area($1) }), area(most) > 0 else {
            return nil
        }
        return most
    }
}

/// A window's title as AppKit draws it: a text of the window's own, outside
/// the app's views, in the title bar, level with the window's close,
/// minimize and zoom buttons. The app draws none of its own there: its
/// toolbar, below the title in Settings, is an element of its own.
enum WindowTitle {
    /// Whether a window's own element of `type`, framed `frame`, is its
    /// title, the window's close button framed `close`.
    static func isTitle(
        _ type: XCUIElement.ElementType, framed frame: CGRect, besideClose close: CGRect
    ) -> Bool {
        type == .staticText && frame.minY < close.maxY && frame.maxY > close.minY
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
