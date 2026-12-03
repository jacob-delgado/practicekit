import Foundation
import Practice
import Testing

struct TrendTests {
    private static let usual = [100.0, 104, 96, 102, 98, 100]

    @Test func tooFewDaysIsNotEnoughYet() {
        // Act & Assert
        #expect(Trend.compare(recent: [120, 125], before: Self.usual) == .notEnoughYet)
        #expect(Trend.compare(recent: [120, 125, 130], before: [100, 100]) == .notEnoughYet)
    }

    @Test func withinTheUsualUpsAndDownsIsAboutTheSame() {
        // Act & Assert
        #expect(Trend.compare(recent: [101, 99, 102], before: Self.usual) == .aboutTheSame)
    }

    @Test func wellAboveTheUsualIsClearlyBetter() {
        // Act & Assert
        #expect(Trend.compare(recent: [112, 115, 114], before: Self.usual) == .clearlyBetter)
    }

    @Test func aLittleAboveIsBetter() {
        // Act & Assert: the usual spread is about 2.8
        #expect(Trend.compare(recent: [104, 104, 105], before: Self.usual) == .better)
    }

    @Test func belowIsSaidPlainly() {
        // Act & Assert
        #expect(Trend.compare(recent: [90, 91, 92], before: Self.usual) == .lower)
    }

    @Test func aFlatHistoryStillNeedsARealChange() {
        // Act & Assert: identical days before; one more BPM is not "clearly better"
        #expect(
            Trend.compare(recent: [81, 81, 81], before: Array(repeating: 80, count: 6))
                == .aboutTheSame)
    }
}

struct StreakTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSince1970: Double(number) * 86_400 + 3_600)
    }

    @Test func missingOneDayKeepsTheRun() {
        // Act: days 1, 2, 4, 5 (3 missed), today is 5
        let streak = Streak.days(
            practiced: [Self.day(1), Self.day(2), Self.day(4), Self.day(5)], today: Self.day(5),
            calendar: Self.calendar)

        // Assert: four practice days in a row by the rule
        #expect(streak.current == 4 && streak.longest == 4)
    }

    @Test func missingTwoDaysEndsIt() {
        // Act: days 1, 2, then 5, 6
        let streak = Streak.days(
            practiced: [Self.day(1), Self.day(2), Self.day(5), Self.day(6)], today: Self.day(6),
            calendar: Self.calendar)

        // Assert
        #expect(streak.current == 2 && streak.longest == 2)
    }

    @Test func aRunLongPastIsOnlyTheLongest() {
        // Act
        let streak = Streak.days(
            practiced: [Self.day(1), Self.day(2), Self.day(3)], today: Self.day(10),
            calendar: Self.calendar)

        // Assert
        #expect(streak.current == 0 && streak.longest == 3)
    }

    @Test func twoSessionsOnOneDayCountOnce() {
        // Act
        let streak = Streak.days(
            practiced: [Self.day(1), Self.day(1) + 7_200], today: Self.day(1),
            calendar: Self.calendar)

        // Assert
        #expect(streak.current == 1)
    }

    @Test func noPracticeIsNoStreak() {
        // Act & Assert
        #expect(Streak.days(practiced: [], today: Self.day(1), calendar: Self.calendar) == (0, 0))
    }
}

struct BestTimesTests {
    @Test func eachSlotIsTheShareOfCleanRepsAndEmptySlotsAreBlank() throws {
        // Arrange: Thursday 1 January 1970, 09:00 and 20:00 UTC
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let morning = Date(timeIntervalSince1970: 9 * 3_600)
        let evening = Date(timeIntervalSince1970: 20 * 3_600)
        let reps = [
            BestTimes.Rep(at: morning, isClean: true), BestTimes.Rep(at: morning, isClean: false),
            BestTimes.Rep(at: evening, isClean: true),
        ]

        // Act
        let grid = BestTimes.grid(reps, calendar: calendar)

        // Assert
        let thursday = try #require(grid[5])
        #expect(thursday[.morning] == 0.5)
        #expect(thursday[.evening] == 1)
        #expect(thursday[.afternoon] == nil)
        #expect(grid[1] == nil)
    }
}

struct PaceCountTests {
    @Test func stepsAreCountedByPace() {
        // Act
        let counts = StepPace.counts([(120, 125), (120, 200), (300, 100), (60, 61)])

        // Assert
        #expect(counts == [.onTime: 2, .over: 1, .early: 1])
    }
}
