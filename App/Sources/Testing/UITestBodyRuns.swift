#if DEBUG
    import SwiftUI

    /// How many times the window's body, the player's and the bottom bar's
    /// were built, and a waveform's peaks drawn, when a UI test asks
    /// (`PRACTICEKIT_UI_TEST_BODY_RUNS=YES`), shown in a line under the
    /// columns. `PlaybackRedrawUITests` holds them all still while a song
    /// plays: a read of the play position in one built it again about
    /// thirty times a second, the window's a whole core, and nothing a
    /// person or a unit test sees told.
    @MainActor
    enum UITestBodyRuns {
        /// What is counted.
        enum Part: String, CaseIterable {
            /// The window's body, built.
            case window
            /// The player's body, built.
            case player
            /// The bottom bar's body, built.
            case bar
            /// A waveform's peaks, drawn.
            case peaks
        }

        static let variable = "PRACTICEKIT_UI_TEST_BODY_RUNS"
        /// What the line is found by.
        static let identifier = "Body runs"

        /// Whether the test asks for the count.
        static let isAsked = ProcessInfo.processInfo.environment[variable] == "YES"

        /// Each part's builds, or drawings, so far.
        private static var counts: [Part: Int] = [:]

        /// Counts one build of `part`'s body, or one drawing of the peaks.
        static func count(_ part: Part) {
            if isAsked { counts[part, default: 0] += 1 }
        }

        /// The counts, read four times a second on a clock of their own,
        /// so the line draws no view but itself: "window 12, player 3,
        /// bar 12, peaks 1".
        struct Line: View {
            var body: some View {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    Text(
                        Part.allCases.map {
                            "\($0.rawValue) \(UITestBodyRuns.counts[$0, default: 0])"
                        }
                        .joined(separator: ", ")
                    )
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
