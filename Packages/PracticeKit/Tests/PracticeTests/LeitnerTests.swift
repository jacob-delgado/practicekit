import Foundation
import Practice
import Testing
import Theory

struct LeitnerTests {
    /// Learned is the last box, the weekly one, wherever the app says
    /// "learned": the deck's line and Progress's count.
    @Test(arguments: [(1, false), (2, false), (3, true)])
    func aCardIsLearnedInTheWeeklyBox(box: Int, learned: Bool) {
        // Act & Assert
        #expect(Leitner.isLearned(box: box) == learned)
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func day(_ number: Int) -> Date {
        Date(timeIntervalSince1970: Double(number) * 86_400 + 3_600)
    }

    @Test func aReviewBeforeTheLookBackLeavesACardDueInEveryBox() {
        // Arrange
        let now = Self.day(10) + 7_200
        let lookBack = Leitner.lookBack(from: now, calendar: Self.calendar)

        // Act
        let dueJustBefore = (1...3).map {
            Leitner.isDue(box: $0, reviewed: lookBack - 1, now: now, calendar: Self.calendar)
        }
        let dueAtIt = Leitner.isDue(box: 3, reviewed: lookBack, now: now, calendar: Self.calendar)

        // Assert
        #expect(dueJustBefore == [true, true, true])
        #expect(!dueAtIt)
    }

    @Test func rightMovesUpAndWrongGoesBackToBoxOne() {
        // Arrange
        let now = Self.day(7)
        let dueInBoxOne = Leitner.Standing(box: 1, reviewed: Self.day(0))
        let dueInBoxThree = Leitner.Standing(box: 3, reviewed: Self.day(0))

        // Act & Assert
        #expect(Leitner.box(after: nil, wasRight: true, now: now, calendar: Self.calendar) == 2)
        #expect(
            Leitner.box(after: dueInBoxOne, wasRight: true, now: now, calendar: Self.calendar) == 2)
        #expect(
            Leitner.box(after: dueInBoxThree, wasRight: true, now: now, calendar: Self.calendar)
                == 3)
        #expect(
            Leitner.box(after: dueInBoxThree, wasRight: false, now: now, calendar: Self.calendar)
                == 1)
    }

    @Test func aRightAnswerBeforeTheCardIsDueKeepsItsBox() {
        // Arrange: in box 2 since yesterday, due in three days
        let standing = Leitner.Standing(box: 2, reviewed: Self.day(0))

        // Act
        let right = Leitner.box(
            after: standing, wasRight: true, now: Self.day(1), calendar: Self.calendar)
        let wrong = Leitner.box(
            after: standing, wasRight: false, now: Self.day(1), calendar: Self.calendar)

        // Assert: answered early it waits its days again; missed, it starts over
        #expect(right == 2)
        #expect(wrong == 1)
    }

    @Test func noAnswerMovesACardWhileTheStandingsAreUnread() {
        // Arrange: the journal's reviews couldn't be read
        let standings = Leitner.Standings.unread

        // Act
        let box = standings.box(
            afterAnswering: "card", wasRight: true, now: Self.day(7), calendar: Self.calendar)

        // Assert: none, rather than one from no standing at all
        #expect(box == nil)
    }

    @Test func anAnswerMovesTheCardFromItsStandingAsRead() {
        // Arrange: in the weekly box since a week ago, so due
        let standings = Leitner.Standings.read([
            "card": Leitner.Standing(box: 3, reviewed: Self.day(0))
        ])

        // Act
        let right = standings.box(
            afterAnswering: "card", wasRight: true, now: Self.day(7), calendar: Self.calendar)
        let new = standings.box(
            afterAnswering: "other", wasRight: true, now: Self.day(7), calendar: Self.calendar)

        // Assert
        #expect(right == 3)
        #expect(new == 2)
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
