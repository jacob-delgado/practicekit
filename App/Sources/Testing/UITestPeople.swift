#if DEBUG
    import Foundation

    /// People added before a UI test, as a person adds them: from
    /// `PRACTICEKIT_UI_TEST_PEOPLE="Alex;Sam"`, Alex then Sam, each a
    /// student, after the first person, so Sam, added last, practices.
    /// Adding someone from the person menu costs a test five clicks and
    /// a name typed; the flows keep tests of their own (`PeopleUITests`,
    /// `WhoIsPracticingUITests`).
    @MainActor
    enum UITestPeople {
        static let variable = "PRACTICEKIT_UI_TEST_PEOPLE"

        /// Adds the people the test asks for through `people`'s own Add,
        /// which the person menu's and Settings' Add call; a relaunch
        /// keeps those its first launch added. `people` is read only when
        /// the test asks for someone: reading them makes them, and a
        /// preview adds its own to the journal first.
        static func addIfAsked(to people: @autoclosure () -> PeopleModel) {
            guard let names = asked, !UITestLibrary.isRelaunch else { return }
            let people = people()
            for name in names { people.add(name: name, role: .student) }
        }

        /// The names the test asks for, in the order they're added.
        private static var asked: [String]? {
            ProcessInfo.processInfo.environment[variable]?.split(separator: ";").map(String.init)
        }
    }
#endif
