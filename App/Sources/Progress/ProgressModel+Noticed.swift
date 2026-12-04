import Foundation
import Journal
import Practice

/// What we noticed, from the session's reps and the lesson days.
extension ProgressModel {
    /// Late nights, breaks and lessons, when there is enough to say.
    func noticed(sessions: [PracticeSession], lessonDays: [Date]) -> [String] {
        let reps = sessions.flatMap(Self.reps).map {
            Noticed.Rep(at: $0.playedAt, isClean: $0.isClean, isColdRun: $0.isColdRun)
        }
        return [
            Noticed.lateNights(reps, calendar: calendar),
            Noticed.breaks(reps, calendar: calendar),
            Noticed.lessons(reps, lessonDays: lessonDays, calendar: calendar),
        ].compactMap { $0 }
    }
}
