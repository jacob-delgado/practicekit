import Foundation
import Journal
import Practice
import PracticeVocabulary

/// The writes that fold a person's days afresh as they save, as the app
/// makes them: a session's end, and a loop saved as a section after it
/// was played on many days.
extension TimingScreens {
    /// How many of the last days the loop saved as a section was played
    /// on, a run of it in each of the song's sittings those days.
    static let loopDays = 120
    /// The loop played, saved as the song's second section.
    private static let loop = RepLoop(seconds: 62...68, leeway: 0.5)

    /// The writes timed for `scene`'s person and song.
    static func writes(_ scene: Scene) -> [Screen] {
        [
            Screen(name: "A session's end", scene: scene) {
                try $0.sessionEnd()
            },
            Screen(
                name: "A loop saved as a section, played on its last \(loopDays) days",
                scene: scene
            ) {
                try await $0.loopSavedAsSection()
            },
        ]
    }

    /// A sitting of the method's steps on the song, five clean at full
    /// speed in its song step, ended as the session's model ends it once
    /// its last step is left (App/Sources/Session/Model/SessionModel+Ending.swift,
    /// `end(at:)`): the step left and the end, which folds the day's
    /// summaries afresh and counts the song's reviews on, then the
    /// longest clean run the summary shows.
    func sessionEnd() throws -> Turns {
        let session = try journal.startSession(
            for: person, song: song, steps: TimingSeed.sitting(reviewing: reviewed ?? song),
            at: now)
        let steps = session.orderedSteps
        for run in 1...Self.inARow {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: 1), in: steps[2],
                at: now.addingTimeInterval(Double(run) * 60))
        }
        let last = steps[steps.count - 1]
        let end = now.addingTimeInterval(1_800)
        try journal.enter(last, at: end.addingTimeInterval(-180))
        return try one { screens in
            try screens.journal.leave(last, at: end)
            try screens.journal.end(
                session, as: .finished, at: end,
                measured: .init(
                    pausedSeconds: 0, tuningSeconds: 120, stepSeconds: steps.map { _ in 180 }))
            _ = screens.journal.longestCleanRun(in: session, passingAt: PracticeRules().cleanToPass)
        }
    }

    /// Save Loop as Section (`Journal.markLoopRuns`), after a run of the
    /// loop in each of the song's sittings on its last ``loopDays`` days:
    /// every one of those days folded afresh, a span of days a write, and
    /// every other day of the person's back to their first seen, finding
    /// none. Those runs are written first, untimed, so the days they touch
    /// are warm.
    func loopSavedAsSection() async throws -> Turns {
        let first = calendar.date(byAdding: .day, value: -Self.loopDays, to: now) ?? now
        let sittings = try journal.sessions(
            for: person, onSong: song, in: DateInterval(start: first, end: now))
        for sitting in sittings where sitting.songID == song && sitting.endedAt != nil {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: 1), covering: .loop,
                over: Self.loop, in: sitting.orderedSteps[2],
                at: sitting.startedAt.addingTimeInterval(600))
        }
        let section = try journal.sections(of: song).all[1].id
        return try await turns { between in
            try await journal.markLoopRuns(
                over: Self.loop.seconds, ofSong: song, for: person, asSection: section,
                between: between)
        }
    }
}
