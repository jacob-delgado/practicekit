#if DEBUG
    import SwiftUI

    /// A line of text too faint to read, under the columns and in the
    /// bottom bar under its parts, when a UI test asks
    /// (`PRACTICEKIT_UI_TEST_FAINT_TEXT=YES`): the audit's canary.
    /// `AccessibilityAuditUITests` checks that the audit fails both, as
    /// contrast went unchecked everywhere for weeks while every audit
    /// passed (the scale of a Retina screen read as 1), and as only the
    /// bar's display is left out of contrast, never the rest of the bar.
    struct UITestFaintText: View {
        static let variable = "PRACTICEKIT_UI_TEST_FAINT_TEXT"
        /// What the line under the columns says, which the test finds it by.
        static let words = "Text too faint to read"
        /// What the line in the bottom bar says.
        static let wordsInTheBar = "Text too faint to read, in the bar"

        /// Whether the test asks for the lines.
        static var isAsked: Bool { ProcessInfo.processInfo.environment[variable] == "YES" }

        /// What this line says.
        var words = Self.words

        var body: some View {
            Text(words)
                .foregroundStyle(.quaternary)
                .padding(8)
                .frame(maxWidth: .infinity)
        }
    }

    #Preview("The audit's faint canary") {
        UITestFaintText()
    }
#endif
