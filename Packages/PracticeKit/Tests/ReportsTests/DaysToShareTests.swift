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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (index, sitting) in sessions.enumerated() {
            let start = now - Double(sitting.daysAgo) * 86_400 - 3_600 + Double(index) * 60
            let session = try journal.startSession(
                for: sam, song: nil, steps: [(.song, 10)], at: start, calendar: calendar)
            try journal.finish(session, at: start + 30, pausedSeconds: 0)
            try journal.rate(session, feeling: .aboutRight, note: sitting.note)
        }
        return (journal, sam)
    }

    /// The days `days` holds read, and the takes counted in them; nil
    /// unless they were read.
    private static func read(_ days: DaysRead) -> (days: DaysToShare, takeCount: Int)? {
        if case .read(let read, let takeCount) = days { (read, takeCount) } else { nil }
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
        // Arrange: a session 20 days ago, outside the last 7 days
        let (journal, sam) = try Self.journal(sessions: [(20, "Long ago.")])

        // Act
        let days = try DaysToShare.read(
            .last7Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar)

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
        #expect(try #require(Self.read(read)).takeCount == 3)
    }

    /// Takes that can't be read leave the days unread, as days that can't
    /// be are: the sheet offers Try Again, and shares nothing meanwhile,
    /// never a report said to hold no takes.
    @Test func takesThatCantBeReadLeaveTheDaysUnread() throws {
        // Arrange
        let (journal, sam) = try Self.journal(sessions: [(0, "Today.")])
        struct NotRead: Error {}

        // Act
        let read = DaysRead.read(
            .last7Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) { _ in
            throw NotRead()
        }

        // Assert
        #expect(Self.read(read) == nil)
    }

    /// The share sheet holds the days read, and reads them again for each
    /// choice: those chosen again take the place of those read before,
    /// each read counting the takes in its own days.
    @Test func aNewChoiceOfDaysReadsThoseDaysAndCountsTheirTakes() throws {
        // Arrange: a session today and one 20 days ago, and the sheet
        // opening, nothing read yet
        let (journal, sam) = try Self.journal(sessions: [(20, "Long ago."), (0, "Today.")])
        var counted: [DateInterval] = []
        var days = DaysRead.reading

        // Act: the last 7 days read
        days = DaysRead.read(
            .last7Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) {
            counted.append($0)
            return 1
        }

        // Assert: the 7 days' notes and takes
        let seven = try #require(Self.read(days))
        #expect(seven.days.notes.map(\.text) == ["Today."])
        #expect(seven.takeCount == 1)

        // Act: the last 30 days chosen
        days = DaysRead.read(
            .last30Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar
        ) {
            counted.append($0)
            return 2
        }

        // Assert: the 30 days' in place of the 7's, each read counting its
        // own days
        let thirty = try #require(Self.read(days))
        #expect(thirty.days.notes.map(\.text) == ["Long ago.", "Today."])
        #expect(thirty.takeCount == 2)
        #expect(
            counted
                == [ReportDays.last7Days, .last30Days].map {
                    $0.interval(at: Self.now, calendar: Self.calendar)
                })
    }

    /// A journal whose reads fail, as one on a drive that's gone does.
    private struct UnreadableJournal: DaysToShareSource {
        func lessonDays(
            for person: Person, in interval: DateInterval, calendar: Calendar
        ) throws -> Set<Date> {
            throw CocoaError(.fileReadNoSuchFile)
        }

        func sessions(
            for person: Person, onDaysIn interval: DateInterval, calendar: Calendar
        ) throws -> [PracticeSession] {
            throw CocoaError(.fileReadNoSuchFile)
        }
    }

    @Test func daysOfAJournalThatCantBeReadAreUnreadableWithNoTakesCounted() throws {
        // Arrange: Sam's journal on a drive that is gone
        let (_, sam) = try Self.journal(sessions: [(0, "Verse clean.")])
        var counted = 0

        // Act
        let read = DaysRead.read(
            .last7Days, for: sam, from: UnreadableJournal(), at: Self.now,
            calendar: Self.calendar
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
        // Arrange: the last 7 days, with a session today or none
        let (journal, sam) = try Self.journal(sessions: practiced ? [(0, "")] : [])

        // Act
        let read = DaysRead.read(
            .last7Days, for: sam, from: journal, at: Self.now, calendar: Self.calendar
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

    @Test func daysFromBeforeThePersonsHistoryBeganSayWhenItDid() throws {
        // Arrange: Sam, added today
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let today = Self.calendar.startOfDay(for: sam.createdAt)
        let said = today.formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: Self.calendar.timeZone))

        // Act
        let month = try DaysToShare.read(
            .last30Days, for: sam, from: journal, at: sam.createdAt, calendar: Self.calendar)
        let day = try DaysToShare.read(
            .chosen(first: today, last: today), for: sam, from: journal, at: sam.createdAt,
            calendar: Self.calendar)

        // Assert: said of the month, not of the day it began
        #expect(
            month.historyStartSaid
                == "Your practice history began on \(said), so the days before it have nothing "
                + "to share.")
        #expect(day.historyStartSaid == nil)
    }

    /// Sam, added late in the evening in one time zone, practices at
    /// once, then chooses days to share in a zone already a day ahead:
    /// the history began on the session's day, not the day after.
    @Test func aHistoryBeganNoLaterThanItsFirstSessionsDay() throws {
        // Arrange: a session a minute after Sam was added, a day behind
        // the zone the days are chosen in
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var behind = Calendar(identifier: .gregorian)
        behind.timeZone = TimeZone(identifier: "Etc/GMT+12") ?? .gmt
        let session = try journal.startSession(
            for: sam, song: nil, steps: [(.song, 10)], at: sam.createdAt + 60, calendar: behind)
        try journal.finish(session, at: sam.createdAt + 90, pausedSeconds: 0)
        var ahead = Calendar(identifier: .gregorian)
        ahead.timeZone = TimeZone(identifier: "Pacific/Kiritimati") ?? .gmt
        let sessionDay = session.day.start(in: ahead)
        let said = sessionDay.formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: ahead.timeZone))

        // Act
        let days = try DaysToShare.read(
            .last30Days, for: sam, from: journal, at: sam.createdAt + 120, calendar: ahead)

        // Assert
        #expect(sessionDay < ahead.startOfDay(for: sam.createdAt))
        #expect(
            days.historyStartSaid
                == "Your practice history began on \(said), so the days before it have nothing "
                + "to share.")
    }
}
