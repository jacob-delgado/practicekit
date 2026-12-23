import Foundation
import Practice
import Testing
import Theory

/// The person's cards read again into the deal as it stands, as the
/// Theory page comes back after a session or another page.
struct CardsReadAgainTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let gMajor = TheoryPage.keys(Key(PitchClass(7)))
    private static let onA = ModeHearing(home: PitchClass(9), sound: .scale)
    /// Days as UTC counts them, so Monday noon and an hour later are one
    /// day wherever the tests run.
    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
    private static let intervals = Cards.all.filter {
        [.intervalsByEar, .intervalSizes].contains($0.deck)
    }

    /// `deck` dealt on Monday beside G major, the person's cards standing
    /// as `standings`.
    private static func deal(
        _ deck: CardDeck, standings: [String: Leitner.Standing] = [:]
    ) -> CardDeal {
        .deal(deck, beside: gMajor, standings: .read(standings), on: monday, hearing: onA)
    }

    /// A card answered `days` before Monday, now in `box`.
    private static func answered(_ days: Double, box: Int) -> Leitner.Standing {
        Leitner.Standing(box: box, reviewed: monday - days * 86_400)
    }

    /// Two cards missed yesterday, as Due deals them on Monday.
    private static let twoMissed = [
        intervals[0].id: answered(1, box: 1), intervals[1].id: answered(1, box: 1),
    ]

    /// The card asked stays, its question or its answer, so leaving the
    /// page never loses the person's place.
    @Test(arguments: [false, true])
    func theCardAskedStaysAsTheCardsAreReadAgain(answerShown: Bool) throws {
        // Arrange
        let dealt = Self.deal(.due, standings: Self.twoMissed)
        let deal = answerShown ? try dealt.turned() : dealt

        // Act
        let read = deal.cardsRead(
            as: .read(Self.twoMissed), beside: Self.gMajor, now: Self.monday + 3_600,
            calendar: Self.utc)

        // Assert
        #expect(read.face == deal.face)
        #expect(read.place == deal.place)
    }

    @Test func aCardAnsweredElsewhereGivesWayAsTheCardsAreReadAgain() throws {
        // Arrange: Due's first card asked here, and answered in another
        // window
        let deal = Self.deal(.due, standings: Self.twoMissed)
        let asked = try #require(deal.face.card)
        let other = try #require(Self.intervals.prefix(2).first { $0 != asked })
        var after = Self.twoMissed
        after[asked.id] = Self.answered(0, box: 2)

        // Act
        let read = deal.cardsRead(as: .read(after), beside: Self.gMajor, now: Self.monday)

        // Assert: the other, at the same place
        #expect(read.face == .question(other))
        #expect(read.position == 0)
    }

    @Test func aDealOfAnEarlierDayIsDealtAgainInTodaysOrder() throws {
        // Arrange: Monday's first card, its answer shown
        let deal = try Self.deal(.intervals).turned()
        let tuesday = Self.monday + 86_400

        // Act: read again on Tuesday
        let read = deal.cardsRead(
            as: .read([:]), beside: Self.gMajor, now: tuesday, calendar: Self.utc)

        // Assert: Tuesday's first card
        let tuesdays = CardDeck.intervals.cards(
            beside: Self.gMajor, dealtOn: tuesday, dealt: [:], standings: [:], now: tuesday)
        #expect(read.day == tuesday)
        #expect(read.face == .question(tuesdays[0]))
    }
}
