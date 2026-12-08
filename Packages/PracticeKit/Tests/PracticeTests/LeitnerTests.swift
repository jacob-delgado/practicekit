import Foundation
import Practice
import Testing

struct LeitnerTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSince1970: Double(number) * 86_400 + 3_600)
    }

    @Test func rightMovesUpAndWrongGoesBackToBoxOne() {
        // Act & Assert
        #expect(Leitner.box(after: 1, wasRight: true) == 2)
        #expect(Leitner.box(after: 3, wasRight: true) == 3)
        #expect(Leitner.box(after: 3, wasRight: false) == 1)
    }

    @Test func eachBoxComesBackAfterItsDays() {
        // Act & Assert
        #expect(
            Leitner.isDue(box: 1, reviewed: Self.day(0), now: Self.day(1), calendar: Self.calendar))
        #expect(
            !Leitner.isDue(box: 2, reviewed: Self.day(0), now: Self.day(2), calendar: Self.calendar)
        )
        #expect(
            Leitner.isDue(box: 2, reviewed: Self.day(0), now: Self.day(3), calendar: Self.calendar))
        #expect(
            !Leitner.isDue(box: 3, reviewed: Self.day(0), now: Self.day(6), calendar: Self.calendar)
        )
        #expect(
            Leitner.isDue(box: 3, reviewed: Self.day(0), now: Self.day(7), calendar: Self.calendar))
    }

    @Test func aNewCardIsDueAndOneReviewedTodayIsNot() {
        // Act & Assert
        #expect(Leitner.isDue(box: 1, reviewed: nil, now: Self.day(5), calendar: Self.calendar))
        #expect(
            !Leitner.isDue(
                box: 1, reviewed: Self.day(5), now: Self.day(5) + 3_600, calendar: Self.calendar))
    }

    @Test(arguments: [(1, "Every day"), (2, "Every 3 days"), (3, "Every week")])
    func eachBoxIsNamedForHowOftenItComesUp(box: Int, name: String) {
        // Act & Assert
        #expect(Leitner.howOften(box: box) == name)
    }
}
