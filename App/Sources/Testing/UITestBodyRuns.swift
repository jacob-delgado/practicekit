#if DEBUG
    import SwiftUI

    /// How many times the window's body and the player's were built, when a
    /// UI test asks (`PRACTICEKIT_UI_TEST_BODY_RUNS=YES`), shown in a line
    /// under the columns. `PlaybackRedrawUITests` holds both still while a
    /// song plays: a read of the play position in either built the whole
    /// window again about thirty times a second, a whole core, and nothing
    /// a person or a unit test sees told.
    @MainActor
    enum UITestBodyRuns {
        static let variable = "PRACTICEKIT_UI_TEST_BODY_RUNS"
        /// What the line is found by.
        static let identifier = "Body runs"

        /// Whether the test asks for the count.
        static let isAsked = ProcessInfo.processInfo.environment[variable] == "YES"

        /// The window's bodies built so far.
        private static var window = 0
        /// The player's bodies built so far.
        private static var player = 0

        /// Counts a build of the window's body.
        static func windowBuilt() {
            if isAsked { window += 1 }
        }

        /// Counts a build of the player's body.
        static func playerBuilt() {
            if isAsked { player += 1 }
        }

        /// The counts, read four times a second on a clock of their own,
        /// so the line draws no view but itself: "window 12, player 3".
        struct Line: View {
            var body: some View {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    Text("window \(UITestBodyRuns.window), player \(UITestBodyRuns.player)")
                        .font(.caption)
                        .accessibilityIdentifier(UITestBodyRuns.identifier)
                }
            }
        }
    }

    #Preview("The count of the bodies built") {
        // As wide as the columns it shows under, at the narrowest window.
        UITestBodyRuns.Line()
            .frame(width: 760)
    }
#endif
