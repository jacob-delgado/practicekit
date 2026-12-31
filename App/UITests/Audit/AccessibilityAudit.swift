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
    ///   bottom bar, a popover, a menu, a window in front; a sheet is drawn
    ///   over the bar, so never the bar over a sheet's). Decided by
    ///   geometry alone (``Placement``), the element's frame against what
    ///   shows it and what covers it, never by the element's type, its
    ///   words or the screen it's on.
    /// - Contrast on the system's translucent materials, where it depends on
    ///   whatever is behind the window: on what the system draws there
    ///   itself, an alert's sheet (which AppKit describes as "alert"),
    ///   where the audit failed a message at 7.8:1 as drawn (2026-12-24);
    ///   a window's title, which AppKit draws in the title bar, on its
    ///   material, in the system's own gray: the audit failed Settings'
    ///   "General" and "Pedals" every time and passed "Library", "People"
    ///   and "Advanced" every time (2026-12-27), each title 5.9:1 on the
    ///   same dithered ground as drawn, and passed every one of them three
    ///   days before; and the label of the sidebar's selected row, which
    ///   AppKit draws white on its selection's highlight, and which the
    ///   audit failed on Today's row at 3.4:1 as drawn in Dark Mode, the
    ///   blue accent tinted by the sidebar's glass (2026-12-30): the HIG
    ///   asks an app to use the system's selection, not to change it. Left
    ///   out only where the picture shows it so, every mark in its frame
    ///   white, on a ground that isn't the sidebar's
    ///   (`isSelectionLabel(framed:in:sidebar:)`), and only in the row
    ///   and its cell: a text the app colors there, or puts in a group
    ///   of its own, is judged as the rest of the sidebar is. Whatever the
    ///   highlight's contrast, as it is the person's accent: white on
    ///   yellow reads 1.6:1. And
    ///   on the materials where the app draws, the sidebar (its outline
    ///   and all in it, told by the tree, as the outline's frame runs
    ///   past the window, over the bar), a popover's
    ///   own window and the inspector column (its content identified
    ///   "Inspector"), what the window's picture draws at 4.5:1 or more:
    ///   the audit failed text there that reads well, the chords popover's
    ///   heading at 7.2:1 and the mixer's footer at 12.5:1 (2026-12-24),
    ///   which passed over an opaque background tried for the check. A
    ///   text there the picture measures under 4.5:1, or can't tell from
    ///   what's beside it (an icon, a cover, a fainter run), stays a
    ///   failure (`isMisjudgedText(framed:in:)`), so a faint caption
    ///   added to the mixer fails (`UITestFaintText`). A sidebar row's
    ///   text holds its icon in its frame, and its cell gives no frame of
    ///   the icon's own, so the picture tells the icon by its mark, the
    ///   first, the others drawn two points or more past it but for what
    ///   is drawn on it, a cover's note, no wider than the row is tall and
    ///   two points, taller than the words beside it, and before marks
    ///   that hold the text's whole label, so it is no short first word;
    ///   holds it to a graphic's 3:1, and what is drawn on it to 3:1
    ///   against it; every other mark to the text's 4.5:1, and what is
    ///   drawn on a first mark that isn't the icon to 4.5:1 against it;
    ///   and keeps a frame that draws no words, or more than three marks,
    ///   a cover's (`isLeftOutInSidebar(framed:labeled:in:)`): the audit
    ///   failed the sidebar's own rows, white at 14.9:1 beside their
    ///   icons at 4.6:1 (2026-12-30). So do its rows and cells,
    ///   which hold the same, their words their text's, and which AppKit
    ///   calls disabled. A control
    ///   there the picture measures under 4.5:1 stays one too, its label
    ///   being text; a
    ///   graphic, an image or a symbol, under 3:1, the contrast WCAG asks
    ///   of one. The audit of macOS 27.3 raised contrast for texts alone,
    ///   none for a faint borderless button, symbol or symbol button in
    ///   the mixer (2026-12-30), so `ContrastInPictureUITests`' pictures
    ///   hold these two rules. One the
    ///   picture can't measure, a bezel or a track and its knob around the
    ///   label, is kept, as nothing shows it reads well
    ///   (`isControlLeftOutOnMaterial(framed:in:)`,
    ///   `isGraphicLeftOutOnMaterial(framed:in:)`); a disabled one is
    ///   left out, which WCAG exempts and AppKit dims.
    ///   A text running past the window, as a popover's can, is left out
    ///   as any such text is: the picture holds only the window. And the
    ///   bottom bar's display (identified "BarDisplay"), on the bar's
    ///   material, one element whose frame holds its two lines of words,
    ///   its figures, its strip and its own rounded ground, so the
    ///   picture can't measure it as one text: the audit failed it while
    ///   the strip was hollow or short, its words at 10.1:1 and the strip
    ///   at 5.7:1 as drawn (2026-12-25), where the material's dither held
    ///   more pixels than either, and passed every one of those states
    ///   over an opaque ground; its renders' numbers are its check. Not
    ///   the rest of the bar, whose buttons and words passed in every run
    ///   on the same material. Decided by where the element sits, never
    ///   by its words.
    /// - Contrast on a text the window's picture draws at 4.5:1 or more,
    ///   wherever it stands: the audit fails a text that reads well by
    ///   what its glyphs draw, off a whole point down the screen and on
    ///   one, where the session's clock failed showing 0:14 and passed
    ///   showing 0:15 in the same frame
    ///   (`AuditFilter.isMisjudgedText(framed:in:)` says what was
    ///   found). The picture measures a frame only when its pixels are
    ///   one text's colors, its glyphs' and their mixes with the ground
    ///   around them (``WindowPicture``), so a faint text measures faint,
    ///   and one beside an icon or a cover, on a chip inside its frame, or
    ///   drawing nothing, isn't measured: each stays a failure, the
    ///   audit's verdict standing. Every rule fails closed so: an issue is
    ///   left out only where the picture shows what is drawn reads well,
    ///   measured in the frame of the element flagged, looked up, never a
    ///   read element of the same words.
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
        let front = windows.firstMatch.frame
        guard let picture = WindowPicture(png: pictureOfStillWindow(), window: front) else {
            throw AuditFailure.pictureUnreadable
        }
        let scale = try scale(of: picture)
        // The windows are read once, and each issue judged against the
        // read: looking up each issue's element took a query of its own,
        // about twenty an audit, and asking a sheet about each of its
        // elements took minutes on CI. Not the app, whose menus took longer
        // to read than the windows.
        let filter = AuditFilter(
            windows: try windows.allElementsBoundByIndex.map { try $0.snapshot() },
            lowResolution: scale < 2, picture: picture)
        try audit(filter)
    }

    /// The issues ``auditAccessibility()`` ignores, as its documentation
    /// lists them.
    struct AuditFilter {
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
        /// The sidebar's outline's frame, which runs past the window,
        /// under the bar or past its last row: where its ground is read.
        private let sidebar: CGRect
        /// The sidebar's outline and all in it.
        private let inSidebar: Set<Identity>
        /// The elements not drawn whole, whose contrast can't be measured.
        private let undrawn: Set<Identity>
        /// The elements the system draws on a translucent material of its
        /// own: a window's title and an alert's sheet.
        private let systemDrawn: Set<Identity>
        /// The sidebar's selected row, its cell and the cell's own texts,
        /// whose label the system draws on its selection's highlight.
        private let onSelection: Set<Identity>
        /// The app's elements on a translucent material of the system's
        /// other than the sidebar's (`inSidebar`): in a popover's own
        /// window, the inspector and the bar's display.
        private let onMaterial: Set<Identity>
        /// The sheet's elements, when one is up.
        private let sheet: Set<Identity>?
        private let lowResolution: Bool
        /// The front window as drawn, to measure a text the audit
        /// misjudges: decoded as the first is measured, and only then.
        private let picture: WindowPicture
        /// The charts' elements.
        private let charts: Set<Identity>
        private let elements: [Read]

        /// The filter for `windows`, read front to back, the first of them
        /// drawn as `picture`.
        @MainActor
        init(
            windows: [any XCUIElementSnapshot], lowResolution: Bool,
            picture: WindowPicture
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
            let outline = elements.first { $0.element.elementType == .outline }?.element
            sidebar = outline?.frame ?? .null
            inSidebar = outline.map { Self.elements(of: [$0]) { _ in true } } ?? []
            undrawn = Placement.undrawn(in: windows.map(PlacedElement.init))
            systemDrawn = Self.drawnBySystem(in: windows)
            onSelection = Self.selectedRow(in: outline)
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
            // name is one to ignore by where it is: an element's
            // description is known without looking the element up, as a
            // property of it is not. Never by what the picture draws in
            // the read's frame: the element flagged may not be the one
            // read, as a menu's text, outside the windows read, may share
            // its words.
            let named = elements(describedAs: element.description)
            if !named.isEmpty, named.allSatisfy({ ignoresByPlace(issue, on: $0) }) {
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
            if !ignored { name(issue, on: snapshot) }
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
            isOutOfReach(read) || isExpected(issue, on: read)
        }

        /// Whether `issue` is to be ignored on the element `read` by where
        /// it is alone, its contrast never measured in the picture.
        @MainActor
        private func ignoresByPlace(_ issue: XCUIAccessibilityAuditIssue, on read: Read) -> Bool {
            guard issue.auditType == .contrast else { return ignores(issue, on: read) }
            return isOutOfReach(read) || leavesOutContrastByPlace(on: read.element)
        }

        /// Whether `read` is out of a person's reach: behind a sheet, or a
        /// tooltip the pointer left showing (it stays where the last test
        /// put it), which is the system's, its text the control's help.
        @MainActor
        private func isOutOfReach(_ read: Read) -> Bool {
            (sheet != nil && !read.isOnSheet) || read.element.elementType == .helpTag
        }

        /// The inspector column's content and the bottom bar's display, as
        /// the app identifies them.
        private static let inspector = "Inspector"
        private static let barDisplay = "BarDisplay"

        /// Whether `element` is a place where the app draws on a translucent
        /// material of the system's: a popover's own window, the inspector,
        /// the bottom bar's display.
        @MainActor
        private static func isOnMaterial(_ element: any XCUIElementSnapshot) -> Bool {
            element.elementType == .popover
                || [inspector, barDisplay].contains(element.identifier)
        }

        /// Whether `element` is a place the system draws on a translucent
        /// material: an alert's sheet.
        @MainActor
        private static func isAlert(_ element: any XCUIElementSnapshot) -> Bool {
            element.elementType == .sheet && element.label == "alert"
        }

        /// The elements of `windows` inside a place where the app draws on
        /// a translucent material, the place's own among them.
        @MainActor
        private static func onSystemMaterial(
            in windows: [any XCUIElementSnapshot]
        ) -> Set<Identity> {
            elements(of: windows, inside: isOnMaterial)
        }

        /// `outline`'s selected row, its cell and the cell's own texts,
        /// where the system draws the row's label on its selection's
        /// highlight: nothing else in the row, no image or control, and no
        /// text in a group of its own.
        @MainActor
        private static func selectedRow(
            in outline: (any XCUIElementSnapshot)?
        ) -> Set<Identity> {
            let rows = (outline?.children ?? []).filter {
                $0.elementType == .outlineRow && $0.isSelected
            }
            let cells = rows.flatMap(\.children).filter { $0.elementType == .cell }
            let texts = cells.flatMap(\.children).filter { $0.elementType == .staticText }
            return Set((rows + cells + texts).map(Identity.init))
        }

        /// The elements of `windows` the system draws on a material: an
        /// alert's sheet and all in it, and each window's title, on its
        /// title bar's.
        @MainActor
        private static func drawnBySystem(
            in windows: [any XCUIElementSnapshot]
        ) -> Set<Identity> {
            var found = elements(of: windows, inside: isAlert)
            for window in windows { found.formUnion(titles(of: window).map(Identity.init)) }
            return found
        }

        /// The elements of `windows` that `isPlace` says are a place, and
        /// all inside one.
        @MainActor
        private static func elements(
            of windows: [any XCUIElementSnapshot],
            inside isPlace: (any XCUIElementSnapshot) -> Bool
        ) -> Set<Identity> {
            var found: Set<Identity> = []
            func visit(_ element: any XCUIElementSnapshot, inside: Bool) {
                let inside = inside || isPlace(element)
                if inside { found.insert(Identity(element)) }
                element.children.forEach { visit($0, inside: inside) }
            }
            windows.forEach { visit($0, inside: false) }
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

        /// Names the element of an issue that fails the test, and what the
        /// window's picture draws in its frame, as text in the results: the
        /// audit's own report shows it only in a screenshot. On the selected
        /// row it adds the frame as the selection label's rule reads it,
        /// edges as the Mac blends text, so the report shows the marks
        /// that rule judged as well as the marks every other rule did.
        @MainActor
        private func name(
            _ issue: XCUIAccessibilityAuditIssue, on element: any XCUIElementSnapshot
        ) {
            let asTheLabel =
                onSelection.contains(Identity(element))
                ? "; as the selection's label, "
                    + Self.selectionLabelReading(framed: element.frame, in: picture)
                : ""
            XCTContext.runActivity(
                named: "Audit issue \"\(issue.compactDescription)\" on element type "
                    + "\(element.elementType.rawValue), label \"\(element.label)\", identifier "
                    + "\"\(element.identifier)\", value \"\(element.value ?? "")\", at \(element.frame), "
                    + "drawn \(picture.reading(of: element.frame))\(asTheLabel)"
            ) { _ in }
        }

        /// Whether `element`, on a material where the app draws, is left
        /// out: a text the window's picture draws readably; a control it
        /// draws at 4.5:1; a graphic it draws at 3:1; a control or graphic
        /// that is disabled, as WCAG asks nothing of an inactive one
        /// (1.4.3) and AppKit dims every disabled control; or the bar's
        /// display, whose frame holds several texts, its strip and its own
        /// ground, which the picture can't measure as one text.
        @MainActor
        private func isLeftOutOnMaterial(_ element: any XCUIElementSnapshot) -> Bool {
            if element.identifier == Self.barDisplay { return true }
            switch element.elementType {
            case .staticText:
                return Self.isMisjudgedText(framed: element.frame, in: picture)
            case _ where !element.isEnabled:
                return true
            case .image:
                return Self.isGraphicLeftOutOnMaterial(framed: element.frame, in: picture)
            default:
                return Self.isControlLeftOutOnMaterial(framed: element.frame, in: picture)
            }
        }

        /// Whether `element`, in the sidebar, is left out: a graphic as
        /// ``isGraphicLeftOutInSidebar(framed:in:)`` says; a control that
        /// is disabled, as on any material; anything else as a text, by
        /// ``isLeftOutInSidebar(framed:labeled:in:)``: a row and its cell
        /// hold its text and icon, their words their text's, and AppKit
        /// calls both disabled.
        @MainActor
        private func isLeftOutInSidebar(_ element: any XCUIElementSnapshot) -> Bool {
            switch element.elementType {
            case .image:
                return Self.isGraphicLeftOutInSidebar(framed: element.frame, in: picture)
            case .staticText, .outlineRow, .cell, .group:
                return Self.isLeftOutInSidebar(
                    framed: element.frame, labeled: LabelWidths(ofTextIn: element), in: picture)
            case _ where !element.isEnabled:
                return true
            default:
                return Self.isLeftOutInSidebar(
                    framed: element.frame, labeled: LabelWidths(ofTextIn: element), in: picture)
            }
        }

        /// Whether `element` is a text the audit misjudges that the window's
        /// picture draws readably.
        @MainActor
        private func isMisjudgedText(_ element: any XCUIElementSnapshot) -> Bool {
            element.elementType == .staticText
                && Self.isMisjudgedText(framed: element.frame, in: picture)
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
                return leavesOutContrast(on: element)
            default:
                return false
            }
        }

        /// Whether a contrast issue on `element` is left out, as
        /// ``auditAccessibility()`` lists what is: by where it is, or by
        /// what the window's picture shows in its frame.
        @MainActor
        func leavesOutContrast(on element: any XCUIElementSnapshot) -> Bool {
            let identity = Identity(element)
            return leavesOutContrastByPlace(on: element)
                || (onSelection.contains(identity)
                    && Self.isSelectionLabel(framed: element.frame, in: picture, sidebar: sidebar))
                || (onMaterial.contains(identity) && isLeftOutOnMaterial(element))
                || (inSidebar.contains(identity) && isLeftOutInSidebar(element))
                || isMisjudgedText(element)
        }

        /// Whether a contrast issue on `element` is left out by where it
        /// is alone: not drawn whole, drawn by the system on its
        /// material, or past the window's frame, which the picture holds.
        @MainActor
        private func leavesOutContrastByPlace(on element: any XCUIElementSnapshot) -> Bool {
            let identity = Identity(element)
            return undrawn.contains(identity) || systemDrawn.contains(identity)
                || !window.contains(element.frame)
        }
    }

    /// Why an audit could not be judged.
    enum AuditFailure: Error, CustomStringConvertible {
        /// The element an issue named changed or went before it could be read.
        case elementChanged(String)
        /// The window's picture couldn't be read.
        case pictureUnreadable
        /// The scale read from the window's picture isn't its display's.
        case scaleMisread(read: Double, display: WindowDisplay)
        /// No display AppKit lists holds the window.
        case noDisplay(window: CGRect, displays: [WindowDisplay])

        var description: String {
            switch self {
            case .elementChanged(let issue):
                "The element flagged \"\(issue)\" changed before it could be checked: "
                    + "hold the screen still (pause, stop or step) before the audit."
            case .pictureUnreadable:
                "The window's picture couldn't be read, so the scale to judge its contrast "
                    + "at can't be told."
            case .scaleMisread(let read, let display):
                "The audit read the window at \(read)x, but it is on \(display), so contrast "
                    + "would be judged at the wrong scale or not at all: fix "
                    + "WindowPicture.scale."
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
    struct Identity: Hashable {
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
