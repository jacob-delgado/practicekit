import Foundation
import Journal
import Testing

struct PracticeWeekTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)  // a Monday, 00:00 UTC
    private static let day = 86_400.0

    /// A week whose first practice is its Tuesday, full, then a short
    /// Thursday, seen on its Friday.
    private static var firstWeek: (PracticeWeek, [Date]) {
        let days = (0..<7).map { start + Double($0) * day }
        let week = PracticeWeek(
            days: days, practice: [days[1]: .full, days[3]: .short],
            firstPracticeDay: days[1], today: days[4])
        return (week, days)
    }

    @Test(arguments: [
        (0, PracticeWeek.Mark.beforeStart), (1, .full), (2, .rest), (3, .short), (4, .ahead),
        (6, .ahead),
    ])
    func aDayIsMarkedFromTheFirstPracticeOn(_ offset: Int, _ mark: PracticeWeek.Mark) {
        // Arrange
        let (week, days) = Self.firstWeek

        // Act
        let marked = week.mark(of: days[offset])

        // Assert
        #expect(marked == mark)
    }

    @Test func aDayMissedAfterAnEarlierWeeksPracticeIsARestDay() {
        // Arrange: practiced the week before, nothing yet this week
        let days = (0..<7).map { Self.start + Double($0) * Self.day }
        let week = PracticeWeek(
            days: days, practice: [:], firstPracticeDay: Self.start - 3 * Self.day,
            today: days[2])

        // Act
        let marks = days.prefix(2).map(week.mark)

        // Assert
        #expect(marks == [.rest, .rest])
    }

    @Test func aWeekCountsItsPracticeDays() {
        // Arrange
        let (week, _) = Self.firstWeek

        // Act
        let count = week.practicedDays

        // Assert
        #expect(count == 2)
    }
}
