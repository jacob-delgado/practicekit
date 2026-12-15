import Foundation
import Journal
import Reports
import Testing

/// The days a report would share, read before the person chooses which
/// notes to keep private.
@MainActor
struct DaysToShareTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A Thursday at noon.
    private static let now = Date(timeIntervalSince1970: 1_796_040_000 + 3 * 86_400)

    /// Sam's journal: sessions `daysAgo` before now, each noted `notes`.
    private static func journal(
        sessions: [(daysAgo: Int, note: String)]
    ) throws -> (Journal, Person) {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (index, sitting) in sessions.enumerated() {
            let start = now - Double(sitting.daysAgo) * 86_400 - 3_600 + Double(index) * 60
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: nil, steps: [("song", 10)], at: start)
            try journal.finish(session, at: start + 30, pausedSeconds: 0)
            try journal.rate(session, feeling: .aboutRight, note: sitting.note)
        }
        return (journal, sam)
    }

    @Test func eachDaysNotesAreReadInTheOrderTheyWerePlayed() throws {
        // Arrange: two sessions today, one yesterday with no note
        let (journal, sam) = try Self.journal(sessions: [
            (0, "Verse clean."), (0, "Chorus rushed."), (1, ""),
        ])

        // Act
        let days = try DaysToShare.read(
            .last30Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(days.hasSessions)
        #expect(days.notes.map(\.day) == [Self.calendar.startOfDay(for: Self.now)])
        #expect(days.notes.map(\.text) == ["Verse clean. Chorus rushed."])
    }

    @Test func daysWithNoSessionHaveNothingToShare() throws {
        // Arrange: a session 20 days ago, outside this week
        let (journal, sam) = try Self.journal(sessions: [(20, "Long ago.")])

        // Act
        let days = try DaysToShare.read(
            .thisWeek, for: sam, from: journal, at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(!days.hasSessions)
        #expect(days.notes.isEmpty)
    }

    @Test func sinceTheLastLessonStartsFromTheLessonRead() throws {
        // Arrange: a lesson 10 days ago, a session before it and one after
        let (journal, sam) = try Self.journal(sessions: [(12, "Before."), (5, "After.")])
        let lesson = Self.now - 10 * 86_400
        try journal.setLessonDay(true, on: lesson, for: sam, calendar: Self.calendar)

        // Act
        let days = try DaysToShare.read(
            .sinceLesson(nil), for: sam, from: journal, at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(days.lastLesson == Self.calendar.startOfDay(for: lesson))
        #expect(days.notes.map(\.text) == ["After."])
    }

    @Test func theTakesCountedAreThoseOfTheDaysRead() throws {
        // Arrange: a lesson 10 days ago, and takes counted as asked
        let (journal, sam) = try Self.journal(sessions: [(5, "After.")])
        let lesson = Self.now - 10 * 86_400
        try journal.setLessonDay(true, on: lesson, for: sam, calendar: Self.calendar)
        var counted: [DateInterval] = []

        // Act
        let read = DaysRead.read(
            .sinceLesson(nil), for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) {
            counted.append($0)
            return 3
        }

        // Assert: once, in the days since the lesson read with them
        #expect(
            counted == [DateInterval(start: Self.calendar.startOfDay(for: lesson), end: Self.now)])
        guard case .read(_, let takeCount) = read else {
            Issue.record("not read: \(read)")
            return
        }
        #expect(takeCount == 3)
    }

    @Test func aNewChoiceOfDaysReadsThoseDaysAndCountsTheirTakes() throws {
        // Arrange: a session today and one 20 days ago, this week read
        let (journal, sam) = try Self.journal(sessions: [(20, "Long ago."), (0, "Today.")])
        var counted: [DateInterval] = []
        let week = DaysRead.read(
            .thisWeek, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) {
            counted.append($0)
            return 1
        }

        // Act: the last 30 days chosen
        let month = DaysRead.read(
            .last30Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) {
            counted.append($0)
            return 2
        }

        // Assert: the month's notes, and its takes, counted in its days
        guard case .read(let weekDays, 1) = week, case .read(let monthDays, let takes) = month
        else {
            Issue.record("not read: \(week), \(month)")
            return
        }
        #expect(weekDays.notes.map(\.text) == ["Today."])
        #expect(monthDays.notes.map(\.text) == ["Long ago.", "Today."])
        #expect(takes == 2)
        #expect(
            counted.last == ReportDays.last30Days.interval(at: Self.now, calendar: Self.calendar))
    }

    @Test func daysOfAJournalThatCantBeReadAreUnreadableWithNoTakesCounted() throws {
        // Arrange: Sam's journal on a drive that is gone
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "DaysRead-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = try Journal(url: folder.appending(path: "journal.store"))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try FileManager.default.removeItem(at: folder)
        var counted = 0

        // Act
        let read = DaysRead.read(
            .thisWeek, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) { _ in
            counted += 1
            return 2
        }

        // Assert: nothing shared until the person can choose which notes
        // to keep private
        #expect(read == .unreadable)
        #expect(counted == 0)
        #expect(!read.canShare(includingRecordings: true))
    }

    /// Takes alone, left out, would send an empty report.
    @Test(arguments: [
        (false, 0, true, DaysRead.NothingToSend.nothingInTheDays),
        (false, 2, true, nil), (false, 2, false, .takesLeftOut), (true, 0, true, nil),
        (true, 2, false, nil),
    ])
    func readDaysAreSharedWhenTheReportWouldHoldASessionOrATake(
        practiced: Bool, takes: Int, includingRecordings: Bool, nothing: DaysRead.NothingToSend?
    ) throws {
        // Arrange: this week, with a session today or none
        let (journal, sam) = try Self.journal(sessions: practiced ? [(0, "")] : [])

        // Act
        let read = DaysRead.read(
            .thisWeek, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) { _ in takes }

        // Assert
        #expect(read.nothingToSend(includingRecordings: includingRecordings) == nothing)
        #expect(read.canShare(includingRecordings: includingRecordings) == (nothing == nil))
    }

    @Test(arguments: [(DaysRead.reading, true), (.unreadable, false)])
    func daysStillBeingReadAreSharedAndDaysThatCantBeReadArent(
        _ read: DaysRead, canShare: Bool
    ) {
        // Act
        let shared = read.canShare(includingRecordings: true)

        // Assert: neither says there's nothing to send
        #expect(shared == canShare)
        #expect(read.nothingToSend(includingRecordings: true) == nil)
    }
}
