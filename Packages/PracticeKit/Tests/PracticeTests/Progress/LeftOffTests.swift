import Foundation
import Practice
import Testing

/// Where a song was left off (docs/design.md, *Coach per step*): the tempo
/// held in the last 90 days; else the last played in them; else, after a
/// break, the last tempo held; else none.
struct LeftOffTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Wednesday, December 9, 2026, at 18:00: the moment asked about.
    private static let today = Date(timeIntervalSince1970: 1_796_839_200)

    /// `bpm` at noon `daysAgo` days before today.
    private static func at(_ bpm: Int, daysAgo: Int) -> (day: Date, bpm: Int) {
        let noon = calendar.date(byAdding: .hour, value: 12, to: calendar.startOfDay(for: today))
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: noon ?? today) ?? today
        return (day, bpm)
    }

    @Test func theLatestTempoHeldInTheLastNinetyDaysIsWhereItWasLeftOff() {
        // Arrange: faster longer ago, slower lately, and played since
        let held = [Self.at(75, daysAgo: 3), Self.at(90, daysAgo: 120), Self.at(70, daysAgo: 10)]

        // Act
        let leftOff = PracticeProgress.leftOff(
            held: held, lastPlayed: Self.at(60, daysAgo: 1), today: Self.today,
            calendar: Self.calendar)

        // Assert
        #expect(leftOff == LeftOff(bpm: 75, source: .heldLately))
        #expect(leftOff?.why == "where you left off")
    }

    /// Today and the 89 days before it are the 90 recent days.
    @Test(arguments: [
        (89, LeftOff(bpm: 80, source: .heldLately)), (90, LeftOff(bpm: 64, source: .playedLately)),
    ])
    func aTempoHeldLongerAgoGivesWayToTheLastPlayedLately(daysAgo: Int, expected: LeftOff) {
        // Arrange: held at 80 only that long ago, played at 64 since
        let held = [Self.at(80, daysAgo: daysAgo)]

        // Act
        let leftOff = PracticeProgress.leftOff(
            held: held, lastPlayed: Self.at(64, daysAgo: 5), today: Self.today,
            calendar: Self.calendar)

        // Assert
        #expect(leftOff == expected)
    }

    /// The reviewer's case: 100 days ago it held 80, then tried 85; back
    /// now, it starts at what held, said as the last tempo held, as it
    /// isn't where they left off.
    @Test func afterABreakTheLastTempoHeldIsWhereToStartNeverOneOnlyTried() {
        // Arrange
        let held = [Self.at(72, daysAgo: 130), Self.at(80, daysAgo: 100)]

        // Act
        let leftOff = PracticeProgress.leftOff(
            held: held, lastPlayed: Self.at(85, daysAgo: 100), today: Self.today,
            calendar: Self.calendar)

        // Assert
        #expect(leftOff == LeftOff(bpm: 80, source: .heldBeforeABreak))
        #expect(leftOff?.why == "the last tempo you held")
    }

    @Test(arguments: [(5, 64), (100, nil)] as [(Int, Int?)])
    func aSongNeverHeldIsLeftOffWhereLastPlayedOnlyLately(daysAgo: Int, bpm: Int?) {
        // Act
        let leftOff = PracticeProgress.leftOff(
            held: [], lastPlayed: Self.at(64, daysAgo: daysAgo), today: Self.today,
            calendar: Self.calendar)

        // Assert: a tempo only tried before a break is never offered
        #expect(leftOff?.bpm == bpm)
    }

    @Test func aSongNeverPlayedIsLeftOffNowhere() {
        // Act
        let leftOff = PracticeProgress.leftOff(
            held: [], lastPlayed: nil, today: Self.today, calendar: Self.calendar)

        // Assert
        #expect(leftOff == nil)
    }
}
