#if DEBUG
    import SwiftUI

    /// Lines of text too faint to read, under the columns, in the bottom
    /// bar under its parts, first in the mixer, last in the sidebar
    /// (``UITestFaintSidebarRows``) and under a song's name in its row,
    /// when a UI test asks (`PRACTICEKIT_UI_TEST_FAINT_TEXT=YES`): the
    /// audit's canary. `AccessibilityAuditUITests` checks that the audit
    /// fails each, as contrast went unchecked everywhere for weeks while
    /// every audit passed (the scale of a Retina screen read as 1), as
    /// only the bar's display is left out of contrast, never the rest of
    /// the bar, and as a text off a whole point, on the inspector's or
    /// the sidebar's material, or on the sidebar's selection, judged by
    /// the window's picture instead, is still kept when it is faint.
    struct UITestFaintText: View {
        static let variable = "PRACTICEKIT_UI_TEST_FAINT_TEXT"
        /// What the line under the columns says, which the test finds it by.
        static let words = "Text too faint to read"
        /// What the line in the bottom bar says.
        static let wordsInTheBar = "Text too faint to read, in the bar"
        /// What the line whose top is off a whole point says: its frame's
        /// half point the picture rounds out to whole pixels.
        static let wordsOffAWholePoint = "Text too faint to read, off a whole point"
        /// What the line in the mixer, on the inspector's material, says.
        static let wordsInTheInspector = "Text too faint to read, in the inspector"
        /// What the line in the sidebar, on its material, says.
        static let wordsInTheSidebar = "Text too faint to read, in the sidebar"
        /// What the line in the sidebar drawn all but unseen says, at a
        /// fiftieth of the label color, 1.05:1, which the picture reads as
        /// nothing drawn.
        static let wordsUnseen = "Text too faint to read, unseen in the sidebar"
        /// What the row in the sidebar whose words are faint past its
        /// icon, as a row's are, says.
        static let wordsPastAnIcon = "Text too faint to read, past an icon"
        /// What the row in the sidebar that starts faint and ends in a
        /// readable count, one text as a section's header with a count
        /// is, is called.
        static let wordsBeforeACount = "Text too faint to read, before a count"
        /// What the line under a song's name says: on the selection's
        /// highlight in the song chosen, where the app's own faint text
        /// fails as anywhere else.
        static let wordsOnTheSelection = "Text too faint to read, on the selection"

        /// Whether the test asks for the lines.
        static var isAsked: Bool { ProcessInfo.processInfo.environment[variable] == "YES" }

        /// What this line says.
        var words = Self.words
        /// Whether its text's top is off a whole point, wherever the
        /// layout above puts the line.
        var isOffAWholePoint = false
        /// Where the line's top is in the window.
        @State private var top: CGFloat = 0

        var body: some View {
            // Half a point lower where the line's top is on a whole point,
            // and the half point taken off below, so the line is as tall
            // either way and its own top stays put.
            let lower: CGFloat = isOffAWholePoint && top == top.rounded() ? 0.5 : 0
            Text(words)
                .foregroundStyle(.quaternary)
                .padding(.top, lower)
                .padding(.bottom, isOffAWholePoint ? 0.5 - lower : 0)
                .padding(8)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .global).minY
                } action: {
                    top = $0
                }
        }
    }

    /// The canary's rows last in the sidebar: a line of its own; one all
    /// but unseen, which the picture reads as nothing drawn; a row's
    /// words faint past the icon the sidebar tints and spaces as its own
    /// rows'; and a word in the quaternary gray with a count at the row's
    /// end in the secondary gray, one text, as the Trash's header with
    /// its count is (`TrashHeader`), whose name is in the system's
    /// header gray, 2.2:1 in Dark Mode.
    struct UITestFaintSidebarRows: View {
        var body: some View {
            UITestFaintText(words: UITestFaintText.wordsInTheSidebar)
            Text(UITestFaintText.wordsUnseen).foregroundStyle(.primary.opacity(0.02))
            Label {
                Text(UITestFaintText.wordsPastAnIcon).foregroundStyle(.quaternary)
            } icon: {
                Image(systemName: "text.alignleft")
            }
            HStack {
                Text(verbatim: "Faint").foregroundStyle(.quaternary)
                Spacer()
                Text(12, format: .number).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(UITestFaintText.wordsBeforeACount)
        }
    }

    #Preview("The audit's faint canary") {
        UITestFaintText()
    }
#endif
