#if DEBUG
    import SwiftUI

    /// Lines of text too faint to read, under the columns, in the bottom
    /// bar under its parts, first in the mixer and last in the sidebar,
    /// when a UI test asks (`PRACTICEKIT_UI_TEST_FAINT_TEXT=YES`): the
    /// audit's canary. `AccessibilityAuditUITests` checks that the audit
    /// fails each, as contrast went unchecked everywhere for weeks while
    /// every audit passed (the scale of a Retina screen read as 1), as
    /// only the bar's display is left out of contrast, never the rest of
    /// the bar, and as a text off a whole point, or on the inspector's
    /// or the sidebar's material, judged by the window's picture instead,
    /// is still kept when it is faint.
    struct UITestFaintText: View {
        static let variable = "PRACTICEKIT_UI_TEST_FAINT_TEXT"
        /// What the line under the columns says, which the test finds it by.
        static let words = "Text too faint to read"
        /// What the line in the bottom bar says.
        static let wordsInTheBar = "Text too faint to read, in the bar"
        /// What the line whose top is off a whole point says.
        static let wordsOffAWholePoint = "Text too faint to read, off a whole point"
        /// What the line in the mixer, on the inspector's material, says.
        static let wordsInTheInspector = "Text too faint to read, in the inspector"
        /// What the line in the sidebar, on its material, says.
        static let wordsInTheSidebar = "Text too faint to read, in the sidebar"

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

    #Preview("The audit's faint canary") {
        UITestFaintText()
    }
#endif
