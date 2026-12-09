#if DEBUG
    import Foundation
    import Journal

    /// Practice before today under UI test and in previews: a song held
    /// at its full speed, 5 clean in a row, on an earlier day, which takes
    /// a day to reach, and maybe played alone since.
    @MainActor
    enum UITestHistory {
        static let variable = "PRACTICEKIT_UI_TEST_HELD_AT_FULL_SPEED"

        /// A song held at `bpm`, 5 clean in a row, on an earlier day (its
        /// full speed, as a test asks for it), and what came the day after.
        struct Held {
            /// What the day after holding it brought, the day before the
            /// test's; with nothing, it was held that day.
            enum After: String {
                case nothing
                /// A clean cold run at full speed with the guitar off.
                case playedAlone = "alone"
                /// Held again, 10 BPM slower.
                case heldSlower = "slower"
            }

            /// The song's folder in the library.
            let path: String
            let bpm: Int
            let after: After
        }

        /// What a test can ask for: "Song 120@120", held yesterday, or
        /// "Song 120@120@alone", held two days ago and played alone
        /// yesterday, or "Song 120@120@slower", held 10 BPM slower
        /// yesterday.
        private static var asked: Held? {
            guard let spec = ProcessInfo.processInfo.environment[variable] else { return nil }
            let parts = spec.split(separator: "@")
            guard parts.count >= 2, let bpm = Int(parts[1]) else { return nil }
            let after = parts.dropFirst(2).first.flatMap { Held.After(rawValue: String($0)) }
            return Held(path: String(parts[0]), bpm: bpm, after: after ?? .nothing)
        }

        /// Records what the test asks for, before `date`, for the person
        /// who practices here, when they have practiced nothing yet: as
        /// the library opens, before Today reads it.
        static func practiceIfAsked(in journal: Journal, on date: Date) throws {
            guard let asked,
                let person = try journal.peopleAddingFirst(named: PeopleModel.firstName()).first,
                try journal.sessions(for: person, in: DateInterval(start: .distantPast, end: date))
                    .isEmpty
            else { return }
            try practice(asked, by: person, in: journal, before: date)
        }

        /// Records `person` holding the song `held` at its full speed the
        /// day before `date`; or two days before, then the day before
        /// either a clean cold run at full speed with the song's guitar
        /// off, one day of the two that make it learned, or holding it 10
        /// BPM slower.
        static func practice(
            _ held: Held, by person: Person, in journal: Journal, before date: Date
        ) throws {
            let day: TimeInterval = 86_400
            let fiveClean = Array(repeating: (clean: true, coldRun: false), count: 5)
            let holding = try journal.startSession(
                for: person, plannedMinutes: 15, songPath: held.path,
                steps: [(kind: "song", minutes: 15)],
                at: date.addingTimeInterval(-(held.after == .nothing ? 1 : 2) * day))
            try play(holding, reps: fiveClean, at: held.bpm, in: journal)
            guard held.after != .nothing else { return }
            let next = try journal.startSession(
                for: person, plannedMinutes: 15, songPath: held.path,
                steps: [(kind: "song", minutes: 15)], at: date.addingTimeInterval(-day))
            switch held.after {
            case .nothing: return
            case .playedAlone:
                try play(
                    next, reps: [(clean: true, coldRun: true)], at: held.bpm, guitar: .silent,
                    in: journal)
            case .heldSlower: try play(next, reps: fiveClean, at: held.bpm - 10, in: journal)
            }
        }

        /// Plays `reps` in `session`'s step at `bpm`, a minute apart, and
        /// ends it.
        private static func play(
            _ session: PracticeSession, reps: [(clean: Bool, coldRun: Bool)], at bpm: Int,
            guitar: GuitarPart = .heard, in journal: Journal
        ) throws {
            guard let step = session.orderedSteps.first else { return }
            for (minute, rep) in reps.enumerated() {
                try journal.recordRep(
                    clean: rep.clean, coldRun: rep.coldRun, tempoBPM: bpm, guitar: guitar,
                    in: step, at: session.startedAt.addingTimeInterval(Double(minute + 1) * 60))
            }
            try journal.end(
                session, as: .finished, at: session.startedAt.addingTimeInterval(15 * 60),
                pausedSeconds: 0, stepSeconds: [15 * 60])
        }
    }
#endif
