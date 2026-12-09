#if DEBUG
    import Foundation
    import Journal
    import Practice

    /// The scale path under UI test: a test can ask for a person who has
    /// passed every scale on it, which takes weeks of practice to reach.
    @MainActor
    enum UITestScales {
        static let variable = "PRACTICEKIT_UI_TEST_SCALES"

        /// Whether the test asks for every scale on the path passed.
        static var everyOnePassed: Bool {
            ProcessInfo.processInfo.environment[variable] == "every-one-passed"
        }

        /// Passes every scale on the path for `person` the day before
        /// `date`, when the test asks for it and none is passed yet.
        static func passEveryOneIfAsked(
            in journal: Journal, for person: Person, on date: Date
        )
            throws
        {
            guard everyOnePassed, try journal.scaleProgress(for: person).isEmpty else { return }
            let dayBefore = date.addingTimeInterval(-86_400)
            for step in ScalePath.beginner {
                let parts = Set(step.gate.map(\.rawValue))
                for part in parts {
                    try journal.pass(
                        part, of: step.id, allParts: parts, for: person, at: dayBefore)
                }
            }
        }
    }
#endif
