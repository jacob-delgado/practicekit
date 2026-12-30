#if DEBUG
    import Foundation
    import Journal
    import Practice

    /// The scale path under UI test: a test can ask for a person who has
    /// passed every scale on it, which takes weeks of practice to reach,
    /// or the first only, the day before, so today it is played from
    /// memory first; or for the first Undo of I Know This One refused.
    @MainActor
    enum UITestScales {
        static let variable = "PRACTICEKIT_UI_TEST_SCALES"

        /// What the test asks for.
        enum Asked: String {
            /// Every scale on the path passed long ago, in the weekly turn.
            case everyOnePassed = "every-one-passed"
            /// The path's first scale passed yesterday, due from memory.
            case firstPassedYesterday = "first-passed-yesterday"
            /// The path's first scale passed three days ago and missed from
            /// memory the day after: due again, a miss away from slipping.
            case firstMissedOnce = "first-missed-once"
        }

        static var asked: Asked? {
            ProcessInfo.processInfo.environment[variable].flatMap(Asked.init)
        }

        /// Whether the test asks for the first Undo of I Know This One to
        /// be refused (`PRACTICEKIT_UI_TEST_SCALE_UNDO=refused-once`).
        private static let undoRefused =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_SCALE_UNDO"] == "refused-once"
        private static var hasRefusedUndo = false

        /// Throws before the first Undo of I Know This One is saved, when
        /// the test asks, as the store refuses a save as invalid: the step
        /// says so, and the next Undo goes through.
        static func refuseUndoIfAsked() throws {
            guard undoRefused, !hasRefusedUndo else { return }
            hasRefusedUndo = true
            throw Journal.Failure.notSaved
        }

        /// Passes what the test asks for, before `date`, for the person
        /// who practices here, when none is passed yet: as the library
        /// opens, before any step reads the path.
        static func passIfAsked(in journal: Journal, on date: Date) throws {
            guard let asked,
                let person = try journal.peopleAddingFirst(named: PeopleModel.firstName()).first,
                try journal.scaleProgress(for: person).isEmpty
            else { return }
            let (steps, daysAgo) =
                switch asked {
                // Weeks ago, past their checks from memory.
                case .everyOnePassed: (ScalePath.beginner, 60)
                case .firstPassedYesterday: (Array(ScalePath.beginner.prefix(1)), 1)
                case .firstMissedOnce: (Array(ScalePath.beginner.prefix(1)), 3)
                }
            let passedAt = date.addingTimeInterval(-Double(daysAgo) * 86_400)
            for step in steps {
                let parts = Set(step.gate.map(\.rawValue))
                for part in parts {
                    try journal.pass(
                        part, of: step.id, allParts: parts, for: person, at: passedAt)
                }
                if asked == .firstMissedOnce {
                    try journal.recordColdRun(
                        of: step.id, clean: false, for: person, at: passedAt + 86_400)
                }
            }
        }
    }
#endif
