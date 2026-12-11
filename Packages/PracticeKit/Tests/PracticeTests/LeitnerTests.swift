import Foundation
import Practice
import Testing
import Theory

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

    @Test func studyOrderPutsDueCardsFirstTheMissedFirstThenNewThenTheRest() throws {
        // Arrange: five cards, two new, one missed and due, one due from
        // box 2, one in box 3 not due yet
        let cards = Array(Cards.all.prefix(5))
        let standings = [
            cards[1].id: Leitner.Standing(box: 2, reviewed: Self.day(0)),
            cards[2].id: Leitner.Standing(box: 1, reviewed: Self.day(2)),
            cards[3].id: Leitner.Standing(box: 3, reviewed: Self.day(2)),
        ]

        // Act
        let order = Leitner.studyOrder(
            cards, standings: standings, now: Self.day(3), calendar: Self.calendar)

        // Assert: the missed card, then box 2's, then the new in their
        // order, then the one not due
        #expect(order.map(\.id) == [cards[2], cards[1], cards[0], cards[4], cards[3]].map(\.id))
    }
}
