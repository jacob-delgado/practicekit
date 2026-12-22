import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song these tests practice and play.
private let song = SongID()

/// The day a session and a counted play count for: the day each began, in
/// the time zone it began in, whichever time zone reads it after.
@MainActor
struct StartedDayTests {
    /// A moment on 2026-12-10 somewhere, and a reader elsewhere for whom
    /// that moment is on another day.
    struct Abroad: Sendable, CustomTestStringConvertible {
        let there: String
        let hour: Int
        let minute: Int
        let reader: String

        var testDescription: String { "\(hour):\(minute) in \(there), read in \(reader)" }

        var thereCalendar: Calendar { StartedDayTests.calendar(there) }
        var readerCalendar: Calendar { StartedDayTests.calendar(reader) }

        /// The moment, at `minutes` past `hour`:`minute` there.
        func moment(plus minutes: Int = 0) -> Date {
            thereCalendar.date(
                from: DateComponents(
                    year: 2026, month: 12, day: 10, hour: hour, minute: minute + minutes))
                ?? .distantPast
        }
    }

    /// Gregorian, in the time zone named `identifier`.
    nonisolated static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
        return calendar
    }

    /// Late in New York, already the next day in Tokyo; just past
    /// midnight in Tokyo, still the day before in New York.
    nonisolated static let abroad = [
        Abroad(there: "America/New_York", hour: 23, minute: 30, reader: "Asia/Tokyo"),
        Abroad(there: "Asia/Tokyo", hour: 0, minute: 30, reader: "America/New_York"),
    ]

    @Test(arguments: abroad)
    func aSessionIsOnTheDayItBeganWhereItBegan(abroad: Abroad) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let session = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: abroad.moment(),
            calendar: abroad.thereCalendar)

        // Assert
        #expect(session.day == DayNumber(abroad.moment(), in: abroad.thereCalendar))
        #expect(session.day != DayNumber(abroad.moment(), in: abroad.readerCalendar))
    }

    /// A play counted as practice at 23:50 abroad is on that day there:
    /// the day of the session begun beside it, not the reader's.
    @Test func aPlayCountedAbroadIsOnTheDayOfTheSessionBesideIt() throws {
        // Arrange: Sam's session begun at 23:40 in New York
        let abroad = Abroad(there: "America/New_York", hour: 23, minute: 40, reader: "Asia/Tokyo")
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: abroad.moment(),
            calendar: abroad.thereCalendar)

        // Act: five minutes' play from 23:50 there, counted as practice
        let play = try #require(
            try journal.recordPlay(
                of: song, for: sam, from: abroad.moment(plus: 10), seconds: 300,
                calendar: abroad.thereCalendar))
        try journal.countAsPractice(play)

        // Assert
        #expect(play.day == session.day)
        #expect(play.day == DayNumber(abroad.moment(plus: 10), in: abroad.thereCalendar))
        #expect(play.day != DayNumber(abroad.moment(plus: 10), in: abroad.readerCalendar))
    }
}
