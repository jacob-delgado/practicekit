#if DEBUG
    import Foundation
    import Journal

    /// Practice before today under UI test: a test can ask for a song held
    /// at a tempo yesterday, 5 clean in a row, which takes a day to reach,
    /// so today's cold run is the first after it.
    @MainActor
    enum UITestHistory {
        static let variable = "PRACTICEKIT_UI_TEST_HELD_YESTERDAY"

        /// The song asked for and the tempo it held, from "Song 120@120".
        private static var asked: (song: String, bpm: Int)? {
            guard let spec = ProcessInfo.processInfo.environment[variable] else { return nil }
            let parts = spec.split(separator: "@")
            guard parts.count == 2, let bpm = Int(parts[1]) else { return nil }
            return (String(parts[0]), bpm)
        }

        /// Records what the test asks for, the day before `date`, for the
        /// person who practices here, when they have practiced nothing
        /// yet: as the library opens, before Today reads it.
        static func practiceIfAsked(in journal: Journal, on date: Date) throws {
            guard let asked,
                let person = try journal.peopleAddingFirst(named: PeopleModel.firstName()).first,
                try journal.sessions(for: person, in: DateInterval(start: .distantPast, end: date))
                    .isEmpty
            else { return }
            let yesterday = date.addingTimeInterval(-86_400)
            let session = try journal.startSession(
                for: person, plannedMinutes: 15, songPath: asked.song,
                steps: [(kind: "song", minutes: 15)], at: yesterday)
            guard let step = session.orderedSteps.first else { return }
            for minute in 0..<5 {
                try journal.recordRep(
                    clean: true, coldRun: false, tempoBPM: asked.bpm, in: step,
                    at: yesterday.addingTimeInterval(Double(minute + 1) * 60))
            }
            try journal.end(
                session, as: .finished, at: yesterday.addingTimeInterval(15 * 60),
                pausedSeconds: 0, stepSeconds: [15 * 60])
        }
    }
#endif
