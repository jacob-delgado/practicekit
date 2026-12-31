import Coaching
import Foundation
import Journal
import Testing

/// The spans "Are you getting better?" compares: the last 7 days, today's
/// included, against the 30 before them, whole days where the person
/// lives, each session on the day it began where it began.
@MainActor
struct GettingBetterSpansTests {
    /// Tuesday, December 15, 2026, at midnight in New York, where Sam
    /// lives.
    private static let today = Date(timeIntervalSince1970: 1_797_310_800)
    /// 10 AM that day.
    private static let now = today + 10 * 3_600
    private static let day: TimeInterval = 86_400

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    private static let newYork = calendar("America/New_York")

    /// Sam's journal, with a finished session begun at each of `starts`,
    /// each where `calendar` names its day.
    private static func journal(
        sessionsAt starts: [Date], calendar: Calendar = newYork
    ) throws -> (Journal, Person) {
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for start in starts {
            let session = try journal.startSession(
                for: sam, song: nil, steps: [(.song, 10)], at: start, calendar: calendar)
            try journal.finish(session, at: start + 2_400, pausedSeconds: 0)
        }
        return (journal, sam)
    }

    /// The start of every session on the days of each of `spans`, read
    /// as Progress reads them, a slice at a time.
    private static func starts(
        of person: Person, in spans: GettingBetterSpans, from journal: Journal
    ) async throws -> (recent: [Date], before: [Date]) {
        func starts(in span: DateInterval) async throws -> [Date] {
            var starts: [Date] = []
            try await journal.readSliceBySlice(
                of: person, in: span, calendar: spans.calendar,
                each: { starts += $0.map(\.startedAt) }, sessionsRead: { _ in })
            return starts
        }
        return (try await starts(in: spans.recent), try await starts(in: spans.before))
    }

    @Test func aSessionPastMidnightIsComparedOnItsDay() async throws {
        // Arrange: a session begun at 11:40 PM in Los Angeles on Tuesday,
        // December 8, a week back: 2:40 AM Wednesday in New York
        let late = Self.today - 6 * Self.day + (2 * 60 + 40) * 60
        let (journal, sam) = try Self.journal(
            sessionsAt: [late], calendar: Self.calendar("America/Los_Angeles"))
        let spans = try #require(GettingBetterSpans(endingOn: Self.now, calendar: Self.newYork))

        // Act
        let starts = try await Self.starts(of: sam, in: spans, from: journal)

        // Assert: Tuesday's, in the 30 days before the last 7
        #expect(starts.recent.isEmpty)
        #expect(starts.before == [late])
    }

    @Test func eachSpanHoldsWholeDays() async throws {
        // Arrange: sessions in New York on the day before the 30 days, at
        // 11 AM; on their first day, at 9 AM; on the day a week back, at
        // 9 AM and 11 AM, either side of 10 AM now; on the first of the
        // last 7 days, and today
        let starts = [(-37, 11), (-36, 9), (-7, 9), (-7, 11), (-6, 9), (0, 9)].map {
            Self.today + Double($0.0) * Self.day + Double($0.1) * 3_600
        }
        let (journal, sam) = try Self.journal(sessionsAt: starts)
        let spans = try #require(GettingBetterSpans(endingOn: Self.now, calendar: Self.newYork))

        // Act
        let sessions = try await Self.starts(of: sam, in: spans, from: journal)

        // Assert: December 9 through today, and the 30 days before,
        // November 9 through December 8
        let firstRecent = Self.today - 6 * Self.day
        #expect(spans.recent == DateInterval(start: firstRecent, end: Self.today + Self.day))
        #expect(spans.before == DateInterval(start: Self.today - 36 * Self.day, end: firstRecent))
        #expect(sessions.recent == [starts[4], starts[5]])
        #expect(sessions.before == [starts[1], starts[2], starts[3]])
    }
}
