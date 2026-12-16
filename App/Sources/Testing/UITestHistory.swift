import PracticeVocabulary

#if DEBUG
    import Foundation
    import Journal
    import Library
    import Practice

    /// Practice before today under UI test and in previews: a song held
    /// at its full speed, 5 clean in a row, on an earlier day, which takes
    /// a day to reach, and maybe played alone since; or a song stuck at a
    /// tempo for days; or a learned song whose review stopped; or a song
    /// played on enough days to compare; or days, each with a note.
    @MainActor
    enum UITestHistory {
        static let variable = "PRACTICEKIT_UI_TEST_HELD_AT_FULL_SPEED"
        static let stuckVariable = "PRACTICEKIT_UI_TEST_STUCK_AT"
        static let reviewStoppedVariable = "PRACTICEKIT_UI_TEST_REVIEW_STOPPED"
        static let comparableVariable = "PRACTICEKIT_UI_TEST_COMPARABLE"
        static let notedDaysVariable = "PRACTICEKIT_UI_TEST_NOTED_DAYS"

        /// A song held at `bpm`, 5 clean in a row, on an earlier day (its
        /// full speed, or under it, as a test asks for it), and what came
        /// the day after.
        struct Held {
            /// What the day after holding it brought, the day before the
            /// test's; with nothing, it was held that day.
            enum After: String {
                case nothing
                /// A clean cold run at full speed with the guitar off.
                case playedAlone = "alone"
            }

            /// The song's folder in the library.
            let path: String
            let bpm: Int
            let after: After
        }

        /// What a test can ask for: "Song 120@120", held yesterday, or
        /// "Song 120@120@alone", held two days ago and played alone
        /// yesterday.
        private static var asked: Held? {
            guard let spec = ProcessInfo.processInfo.environment[variable] else { return nil }
            let parts = spec.split(separator: "@")
            guard parts.count >= 2, let bpm = Int(parts[1]) else { return nil }
            let after = parts.dropFirst(2).first.flatMap { Held.After(rawValue: String($0)) }
            return Held(path: path(ofSong: String(parts[0])), bpm: bpm, after: after ?? .nothing)
        }

        /// What a test can ask for: "Song 120@100", the song played on
        /// each of the six days before, clean but never faster than 100 BPM.
        private static var askedStuck: (path: String, bpm: Int)? {
            guard let spec = ProcessInfo.processInfo.environment[stuckVariable] else { return nil }
            let parts = spec.split(separator: "@")
            guard parts.count == 2, let bpm = Int(parts[1]) else { return nil }
            return (path(ofSong: String(parts[0])), bpm)
        }

        /// The journal's path of the sample song `name`, by its folder
        /// (``UITestLibrary/songFolder(_:in:)``).
        private static func path(ofSong name: String) -> String {
            "\(SongFolder.songsFolderName)/\(SongID(sampleNamed: name).folderName)"
        }

        /// What a test can ask for: "Song B", a song learned a week
        /// before, whose review the day before stopped.
        private static var askedReviewStopped: (name: String, path: String)? {
            ProcessInfo.processInfo.environment[reviewStoppedVariable].map {
                ($0, path(ofSong: $0))
            }
        }

        /// What a test can ask for: "Song B", a song played on five days
        /// two weeks before and on the two days before: enough days for
        /// Progress to compare the last 7 days against the 30 before them.
        private static var askedComparable: String? {
            ProcessInfo.processInfo.environment[comparableVariable].map(path(ofSong:))
        }

        /// What a test can ask for: "20", a session with a note on each of
        /// the 20 days before.
        private static var askedNotedDays: Int? {
            guard let spec = ProcessInfo.processInfo.environment[notedDaysVariable],
                let days = Int(spec), days > 0
            else { return nil }
            return days
        }

        /// Records what the test asks for, before `date`, for the person
        /// who practices here, when they have practiced nothing yet: as
        /// the library opens, before Today reads it.
        static func practiceIfAsked(in journal: Journal, on date: Date) throws {
            guard
                asked != nil || askedStuck != nil || askedReviewStopped != nil
                    || askedComparable != nil || askedNotedDays != nil,
                let person = try journal.peopleAddingFirst(named: PeopleModel.firstName()).first,
                try journal.sessions(for: person, in: DateInterval(start: .distantPast, end: date))
                    .isEmpty
            else { return }
            if let asked { try practice(asked, by: person, in: journal, before: date) }
            if let askedStuck {
                try practiceStuck(
                    askedStuck.path, at: askedStuck.bpm, by: person, in: journal, before: date)
            }
            if let askedReviewStopped {
                try reviewStopped(
                    askedReviewStopped.path, titled: askedReviewStopped.name, by: person,
                    in: journal, before: date)
            }
            if let askedComparable {
                try practiceComparable(askedComparable, by: person, in: journal, before: date)
            }
            if let askedNotedDays {
                try note(days: askedNotedDays, by: person, in: journal, before: date)
            }
        }

        /// Records `person` finishing a session on each of the `days` days
        /// before `date`, each with a note saying which day it was.
        private static func note(
            days: Int, by person: Person, in journal: Journal, before date: Date
        ) throws {
            for day in 1...days {
                let session = try journal.startSession(
                    for: person, plannedMinutes: 15, songPath: nil,
                    steps: [(kind: .song, minutes: 15)], at: noon(days + 1 - day, before: date))
                try journal.finish(
                    session, at: session.startedAt.addingTimeInterval(15 * 60), pausedSeconds: 0)
                try journal.rate(
                    session, feeling: nil, note: "Day \(day): the chorus change is still slow")
            }
        }

        /// Records `person` playing the song at `path` on five days two
        /// weeks before `date` and on the two days before it, 3 clean of 4
        /// at 100 BPM each day.
        private static func practiceComparable(
            _ path: String, by person: Person, in journal: Journal, before date: Date
        ) throws {
            for days in [14, 13, 12, 11, 10, 2, 1] {
                let session = try journal.startSession(
                    for: person, plannedMinutes: 15, songPath: path,
                    steps: [(kind: .song, minutes: 15)], at: noon(days, before: date))
                let reps = [true, true, false, true].map { (clean: $0, coldRun: false) }
                try play(session, reps: reps, at: 100, in: journal)
            }
        }

        /// Records the song at `path`, titled `title`, learned by `person` a
        /// week before `date`, and its review the day before, which
        /// stopped: one more stop makes it fading.
        private static func reviewStopped(
            _ path: String, titled title: String, by person: Person, in journal: Journal,
            before date: Date
        ) throws {
            try journal.setStatus(.ableToPlay, of: path, for: person, at: noon(7, before: date))
            let review = SessionStep.Plan(
                kind: .review, minutes: 4, title: title, item: .song(path: path))
            let session = try journal.startSession(
                for: person, plannedMinutes: 4, songPath: nil, steps: [review],
                at: noon(1, before: date))
            guard let step = session.orderedSteps.first else { return }
            let runAt = session.startedAt.addingTimeInterval(60)
            try journal.recordRep(
                clean: false, coldRun: false, tempoBPM: 120, guitar: .silent, in: step, at: runAt)
            try journal.keepRunThrough(
                ReviewRun.Rating(kind: .review, ending: .stopped), ofRunAt: runAt, in: step)
            try journal.end(
                session, as: .finished, at: session.startedAt.addingTimeInterval(4 * 60),
                pausedSeconds: 0, stepSeconds: [4 * 60])
        }

        /// Records `person` playing the song at `path` on each of the six
        /// days before `date`, 3 clean of 4 and never faster than `bpm`:
        /// stuck there.
        private static func practiceStuck(
            _ path: String, at bpm: Int, by person: Person, in journal: Journal,
            before date: Date
        ) throws {
            for days in (1...6).reversed() {
                let session = try journal.startSession(
                    for: person, plannedMinutes: 15, songPath: path,
                    steps: [(kind: .song, minutes: 15)], at: noon(days, before: date))
                let reps = [true, true, false, true].map { (clean: $0, coldRun: false) }
                try play(session, reps: reps, at: bpm, in: journal)
            }
        }

        /// Records `person` holding the song `held` at its full speed the
        /// day before `date`; or two days before, then the day before a
        /// clean cold run at full speed with the song's guitar off, one
        /// day of the two that make it learned.
        static func practice(
            _ held: Held, by person: Person, in journal: Journal, before date: Date
        ) throws {
            let fiveClean = Array(repeating: (clean: true, coldRun: false), count: 5)
            let holding = try journal.startSession(
                for: person, plannedMinutes: 15, songPath: held.path,
                steps: [(kind: .song, minutes: 15)],
                at: noon(held.after == .nothing ? 1 : 2, before: date))
            try play(holding, reps: fiveClean, at: held.bpm, in: journal)
            guard held.after != .nothing else { return }
            let next = try journal.startSession(
                for: person, plannedMinutes: 15, songPath: held.path,
                steps: [(kind: .song, minutes: 15)], at: noon(1, before: date))
            switch held.after {
            case .nothing: return
            case .playedAlone:
                try play(
                    next, reps: [(clean: true, coldRun: true)], at: held.bpm, guitar: .silent,
                    in: journal)
            }
        }

        /// Noon `days` days before `date`'s day: a session's reps a minute
        /// apart stay on its day whatever the time now, even near midnight.
        private static func noon(_ days: Int, before date: Date) -> Date {
            let calendar = Calendar.current
            let day =
                calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: date))
                ?? date
            return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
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
