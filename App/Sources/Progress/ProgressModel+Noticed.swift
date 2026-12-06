import Foundation
import Journal
import Practice

/// What we noticed, from the sessions' reps, the lesson days and the
/// slow-downs taken.
extension ProgressModel {
    /// Late nights, breaks, lessons and slowing down, when there is enough
    /// to say.
    func noticed(
        sessions: [PracticeSession], lessonDays: [Date], for person: Person,
        in interval: DateInterval
    ) throws -> [String] {
        let slowDowns = (try journal?.helpTaken(for: person, in: interval) ?? [])
            .filter { $0.suggestion.hasPrefix("Slow down") }.map(\.at)
        let reps = sessions.flatMap(Self.reps).map {
            Noticed.Rep(at: $0.playedAt, isClean: $0.isClean, isColdRun: $0.isColdRun)
        }
        return [
            Noticed.lateNights(reps, calendar: calendar),
            Noticed.breaks(reps, calendar: calendar),
            Noticed.lessons(reps, lessonDays: lessonDays, calendar: calendar),
            Noticed.slowingDown(reps, slowDowns: slowDowns),
        ].compactMap { $0 }
    }
}
