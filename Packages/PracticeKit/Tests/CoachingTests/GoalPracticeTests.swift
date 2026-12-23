import Coaching
import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The practice a goal is measured by, on its days: each session on the
/// day it began where it began; and goals checked off as it meets them,
/// so a session's summary, drawn as it ends, counts the goals it met.
@MainActor
struct GoalPracticeTests {
    /// Tuesday, December 15, 2026, at midnight in New York, where Sam
    /// lives.
    private static let today = Date(timeIntervalSince1970: 1_797_310_800)

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    /// Sam begins a session at `start` where `calendar` names its day,
    /// and practices `minutes`.
    private static func practice(
        _ minutes: Int, at start: Date, calendar: Calendar, by sam: Person, in journal: Journal
    ) throws {
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.song, minutes)], at: start, calendar: calendar)
        try journal.finish(session, at: start + Double(minutes) * 60, pausedSeconds: 0)
    }

    /// Since today: today's minutes; since yesterday: both days'.
    @Test(arguments: [(daysBack: 0, minutes: 15), (daysBack: 1, minutes: 35)])
    func aSessionPastMidnightCountsForTheDayItBegan(daysBack: Int, minutes: Int) throws {
        // Arrange: 20 minutes from 11:40 PM Monday in Los Angeles, 2:40 AM
        // today in New York, and 15 from 9 AM today in New York
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let newYork = Self.calendar("America/New_York")
        try Self.practice(
            20, at: Self.today + (2 * 60 + 40) * 60,
            calendar: Self.calendar("America/Los_Angeles"), by: sam, in: journal)
        try Self.practice(15, at: Self.today + 9 * 3_600, calendar: newYork, by: sam, in: journal)
        let today = DayNumber(Self.today, in: newYork)
        let first = try #require(DayNumber(rawValue: today.rawValue - daysBack))

        // Act
        let practice = try journal.practice(
            of: sam, from: first, asOf: Self.today + 10 * 3_600, calendar: newYork)

        // Assert: Monday's late session on Monday
        #expect(practice.minutes == minutes)
    }

    /// A 20-minute goal: met by 20 minutes, not by 19.
    @Test(arguments: [(minutes: 20, isMet: true), (minutes: 19, isMet: false)])
    func aGoalTheSessionMetReadsMetAsItEnds(minutes: Int, isMet: Bool) throws {
        // Arrange: the goal, and a session of `minutes` from 9 AM, ended
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let newYork = Self.calendar("America/New_York")
        let start = Self.today + 9 * 3_600
        try journal.addGoal(.minutes(20), source: .person, for: sam, on: start, calendar: newYork)
        try Self.practice(minutes, at: start, calendar: newYork, by: sam, in: journal)
        let end = start + Double(minutes) * 60

        // Act
        try journal.checkOffGoalsMet(
            journal.goals(for: sam, on: start, calendar: newYork), of: sam, onDayOf: start,
            asOf: end, cleanToPass: 5, calendar: newYork)

        // Assert: the summary's read, at once
        let goals = try journal.goals(for: sam, on: start, calendar: newYork)
        #expect(goals.map(\.isDone) == [isMet])
    }
}
