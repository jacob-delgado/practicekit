import Foundation
import Journal
import PracticeVocabulary

/// The two spans "Are you getting better?" compares (docs/design.md,
/// *Progress*): the last 7 days, today's included, against the 30 before
/// them, whole days where the person is.
public struct GettingBetterSpans: Equatable, Sendable {
    /// The last 7 days, from the first's start to tomorrow's.
    public let recent: DateInterval
    /// The 30 days before them.
    public let before: DateInterval
    /// The calendar that names their days.
    public let calendar: Calendar

    /// The spans that end with `now`'s day in `calendar`; nil past the
    /// days the journal keeps.
    public init?(endingOn now: Date, calendar: Calendar) {
        let today = DayNumber(now, in: calendar).rawValue
        guard let firstBefore = DayNumber(rawValue: today - 36),
            let firstRecent = DayNumber(rawValue: today - 6),
            let tomorrow = DayNumber(rawValue: today + 1)
        else { return nil }
        recent = DateInterval(
            start: firstRecent.start(in: calendar), end: tomorrow.start(in: calendar))
        before = DateInterval(
            start: firstBefore.start(in: calendar), end: firstRecent.start(in: calendar))
        self.calendar = calendar
    }
}

extension Journal {
    /// Hands `read` `person`'s finished sessions on the days of each of
    /// `spans`, each on the day it counts for, oldest first, with their
    /// steps and reps, as ``withSessions(for:onDaysIn:calendar:_:)``
    /// hands them: good only during the call.
    public func withSessions<Value>(
        for person: Person, in spans: GettingBetterSpans,
        _ read: (_ recent: [PracticeSession], _ before: [PracticeSession]) throws -> Value
    ) throws -> Value {
        let calendar = spans.calendar
        return try withSessions(for: person, onDaysIn: spans.recent, calendar: calendar) { recent in
            try withSessions(for: person, onDaysIn: spans.before, calendar: calendar) {
                try read(recent, $0)
            }
        }
    }
}
