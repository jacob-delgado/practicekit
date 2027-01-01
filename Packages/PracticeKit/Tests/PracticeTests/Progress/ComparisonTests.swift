import Foundation
import Practice
import Testing

/// A measure of getting better: nothing yet, how far from a verdict, or
/// the verdict with the figures behind it.
struct ComparisonTests {
    @Test func nothingInEitherSpanIsNothingYet() {
        // Arrange
        let comparison = Comparison(recent: [], before: [])

        // Act
        let reading = comparison.reading

        // Assert
        #expect(reading == .nothingYet)
        #expect(comparison.trend == .notEnoughYet)
    }

    @Test func belowTheFloorSaysHowFarEachSpanIs() {
        // Arrange: 1 recent session and 4 earlier, short of 3 and 5
        let comparison = Comparison(recent: [0.5], before: [0.5, 0.6, 0.7, 0.8])

        // Act
        let reading = comparison.reading

        // Assert
        let recent = SoFar(1, of: 3)
        let before = SoFar(4, of: 5)
        #expect(reading == .soFar(recent: recent, before: before))
        #expect(
            Comparison.said(recent: recent, before: before, counting: "sessions")
                == "1 of 3 sessions in the last 7 days and 4 of 5 in the 30 before, so far")
    }

    /// Days say "the last 7", as a verdict's evidence does: "days in the
    /// last 7 days" says days twice.
    @Test func daysSoFarNameTheLast7Once() {
        // Act
        let said = Comparison.said(
            recent: SoFar(1, of: 3), before: SoFar(4, of: 5), counting: "days")

        // Assert
        #expect(said == "1 of 3 days in the last 7 and 4 of 5 in the 30 before, so far")
    }

    @Test func aSpanWithEnoughIsLeftUnsaid() {
        // Act
        let recentShort = Comparison.said(
            recent: SoFar(1, of: 3), before: SoFar(6, of: 5), counting: "sessions")
        let beforeShort = Comparison.said(
            recent: SoFar(3, of: 3), before: SoFar(1, of: 5), counting: "days")

        // Assert
        #expect(recentShort == "1 of 3 sessions in the last 7 days, so far")
        #expect(beforeShort == "1 of 5 days in the 30 days before, so far")
    }

    /// A verdict's evidence names the spans as the heading does, "the
    /// last 7 days against the 30 before them", never "recent" and
    /// "earlier".
    @Test(arguments: [
        ("sessions", "5 sessions in the last 7 days and 9 in the 30 before"),
        ("days", "5 days in the last 7 and 9 in the 30 before"),
    ])
    func aVerdictIsFromTheSpansAsTheHeadingNamesThem(things: String, said: String) {
        // Act
        let from = Comparison.from(recent: 5, before: 9, counting: things)

        // Assert
        #expect(from == said)
    }

    /// "About the same" beside 60% against 78% reads as a slip glossed
    /// over unless it says the gap is within the usual ups and downs.
    @Test(arguments: [
        ([0.6, 0.6, 0.6], [1, 0.3, 1, 0.6, 1], true),
        ([0.78, 0.78, 0.78], [1, 0.3, 1, 0.6, 1], false),
        ([0.9, 0.9, 0.9], [0.5, 0.52, 0.5, 0.48, 0.5], false),
    ])
    func aboutTheSameSaysWhenItsFiguresDiffer(recent: [Double], before: [Double], says: Bool) {
        // Arrange: 78% before across a wide spread, or 50% across a
        // narrow one
        let comparison = Comparison(recent: recent, before: before)

        // Act
        let within = comparison.isWithinUsualThoughDifferent

        // Assert
        #expect(within == says)
    }

    /// Each span's average is summed in one order, so a verdict comes out
    /// alike however its values came: a dictionary's order changes from
    /// launch to launch, and the last bits of a sum with it.
    @Test func aVerdictComesOutAlikeWhateverItsValuesOrder() {
        // Arrange: 0.1 + 0.2 + 0.3 and 0.3 + 0.2 + 0.1 differ in the last bit
        let values = [0.1, 0.2, 0.3, 0.4, 0.5]

        // Act
        let forward = Comparison(recent: [0.1, 0.2, 0.3], before: values).reading
        let backward = Comparison(recent: [0.3, 0.2, 0.1], before: values.reversed()).reading

        // Assert
        #expect(forward == backward)
    }

    /// A clean share steady or lower while best clean tempo climbs is
    /// the method working, not a slip: beside a tempo verdict of Better or
    /// Clearly better, the clean share says so.
    @Test(arguments: [
        (Trend.clearlyBetter, "72% → 70% clean as your tempo rose"),
        (.better, "72% → 70% clean as your tempo rose"),
        (.aboutTheSame, "72% → 70% clean"), (.lower, "72% → 70% clean"),
        (.notEnoughYet, "72% → 70% clean"),
    ])
    func aCleanShareSaysWhenTheTempoRose(tempo: Trend, said: String) {
        // Arrange: 72% clean before, 70% lately
        let comparison = Comparison(
            recent: [0.69, 0.70, 0.71], before: [0.70, 0.72, 0.74, 0.72, 0.72])

        // Act
        let figure = comparison.cleanSharesFigure(besideTempo: tempo)

        // Assert
        #expect(figure == said)
    }

    @Test func aVerdictCarriesEachSpansAverage() {
        // Arrange: 72% clean before, 75% lately
        let comparison = Comparison(
            recent: [0.74, 0.75, 0.76], before: [0.70, 0.72, 0.74, 0.72, 0.72])

        // Act
        let reading = comparison.reading

        // Assert
        guard case .verdict(let trend, let recent, let before) = reading else {
            Issue.record("No verdict: \(reading)")
            return
        }
        #expect(trend == .clearlyBetter)
        #expect((recent * 100).rounded() == 75)
        #expect((before * 100).rounded() == 72)
        #expect(comparison.sharesFigure == "72% → 75%")
    }

    @Test func noFiguresBeforeAVerdict() {
        // Arrange
        let comparison = Comparison(recent: [1], before: [1])

        // Act & Assert
        #expect(comparison.sharesFigure == nil)
        #expect(comparison.changeFigure(more: "faster", fewer: "slower") == nil)
        #expect(comparison.cleanFigure == nil)
    }

    @Test(arguments: [
        (1.04, "4% faster than before"), (0.98, "2% slower than before"),
        (1.001, "The same as before"),
    ])
    func aChangeOnItsOwnAverageSaysHowMuch(recent: Double, said: String) {
        // Arrange: each item's earlier values average 1, its own pace
        let comparison = Comparison(
            recent: Array(repeating: recent, count: 3), before: [0.98, 1.02, 1, 1, 1])

        // Act
        let figure = comparison.changeFigure(more: "faster", fewer: "slower")

        // Assert
        #expect(figure == said)
    }

    @Test func cleanOrNotIsCountedEachSpan() {
        // Arrange: 4 of 6 cold runs clean lately, 3 of 10 before
        let comparison = Comparison(
            recent: [1, 1, 0, 1, 0, 1], before: [1, 0, 0, 1, 0, 0, 0, 1, 0, 0])

        // Act
        let figure = comparison.cleanFigure

        // Assert
        #expect(figure == "4 of 6 clean, against 3 of 10 before")
    }

    /// The first comparison's day, for someone who practices each day from
    /// today: 5 days of practice a week or more back and 3 in the last 7
    /// days, as the floors ask.
    @Test(arguments: [
        // A first practice today: five days from today on, then 7 days.
        (practiced: [0], first: 11),
        // Five days two weeks back, and the last two: today, practicing.
        (practiced: [-14, -13, -12, -11, -10, -2, -1], first: 0),
        // Five days up to a week back, the last of them in the 30 days
        // before the last 7, and the last two: today.
        (practiced: [-11, -10, -9, -8, -7, -2, -1], first: 0),
        // The last four days: one more, then 7 days.
        (practiced: [-3, -2, -1, 0], first: 8),
        // Only two months back, which no comparison reaches: from today.
        (practiced: [-64, -63, -62, -61, -60], first: 11),
    ])
    func theFirstComparisonComesOnceEachSpanCanHoldEnoughDays(
        practiced: [Int], first: Int
    ) {
        // Arrange
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let today = Date(timeIntervalSince1970: 1_796_947_200)  // 2026-12-11 00:00 UTC
        let days = practiced.map { today + Double($0) * 86_400 + 18 * 3_600 }

        // Act
        let day = Comparison.firstVerdictDay(
            practiceDays: days, today: today + 9 * 3_600, calendar: calendar)

        // Assert
        #expect(day == today + Double(first) * 86_400)
    }
}
