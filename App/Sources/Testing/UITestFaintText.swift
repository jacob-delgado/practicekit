#if DEBUG
    import SwiftUI

    /// A line of text too faint to read, under the columns, when a UI test
    /// asks (`PRACTICEKIT_UI_TEST_FAINT_TEXT=YES`): the audit's canary.
    /// `AccessibilityAuditUITests` checks that the audit fails it, as
    /// contrast went unchecked everywhere for weeks while every audit
    /// passed (the scale of a Retina screen read as 1).
    struct UITestFaintText: View {
        static let variable = "PRACTICEKIT_UI_TEST_FAINT_TEXT"
        /// What the line says, which the test finds it by.
        static let words = "Text too faint to read"

        /// Whether the test asks for the line.
        static var isAsked: Bool { ProcessInfo.processInfo.environment[variable] == "YES" }

        var body: some View {
            Text(Self.words)
                .foregroundStyle(.quaternary)
                .padding(8)
                .frame(maxWidth: .infinity)
        }
    }

    #Preview("The audit's faint canary") {
        UITestFaintText()
    }
#endif
