import Foundation
import Practice
import Testing

/// Where a song was left off (docs/design.md, *Song steps*): the tempo
/// held in the last 90 days, else the last played, however long ago.
struct LeftOffTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Wednesday, December 9, 2026, at 18:00: the moment asked about.
    private static let today = Date(timeIntervalSince1970: 1_796_839_200)

    /// `bpm` held at noon `daysAgo` days before today.
    private static func held(_ bpm: Int, daysAgo: Int) -> (day: Date, bpm: Int) {
        let noon = calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: today))
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: noon ?? today) ?? today
        return (day, bpm)
    }

    @Test func theLatestTempoHeldInTheLastNinetyDaysIsWhereItWasLeftOff() {
        // Arrange: faster longer ago, slower lately, and played since
        let held = [
            Self.held(75, daysAgo: 3), Self.held(90, daysAgo: 120), Self.held(70, daysAgo: 10),
        ]

        // Act
        let leftOff = PracticeProgress.leftOffBPM(
            held: held, lastPlayedBPM: 60, today: Self.today, calendar: Self.calendar)

        // Assert
        #expect(leftOff == 75)
    }

    /// Today and the 89 days before it are the 90 recent days.
    @Test(arguments: [(89, 80), (90, 64)])
    func aTempoHeldLongerAgoGivesWayToTheLastPlayed(daysAgo: Int, leftOffBPM: Int) {
        // Arrange: held at 80 only that long ago, last played at 64
        let held = [Self.held(80, daysAgo: daysAgo)]

        // Act
        let leftOff = PracticeProgress.leftOffBPM(
            held: held, lastPlayedBPM: 64, today: Self.today, calendar: Self.calendar)

        // Assert
        #expect(leftOff == leftOffBPM)
    }

    @Test func aSongNeverHeldIsLeftOffWhereLastPlayedAndOneNeverPlayedNowhere() {
        // Act
        let played = PracticeProgress.leftOffBPM(
            held: [], lastPlayedBPM: 64, today: Self.today, calendar: Self.calendar)
        let never = PracticeProgress.leftOffBPM(
            held: [], lastPlayedBPM: nil, today: Self.today, calendar: Self.calendar)

        // Assert
        #expect(played == 64)
        #expect(never == nil)
    }
}
