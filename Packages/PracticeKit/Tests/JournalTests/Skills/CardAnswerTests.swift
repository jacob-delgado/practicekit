import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct CardAnswerTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let dayLength: TimeInterval = 86_400
    private static let day = DateInterval(start: noon - 43_200, duration: dayLength)

    /// Noon, `offset` days after the first.
    private static func noon(_ offset: Int) -> Date { noon + Double(offset) * dayLength }

    /// Every answer ever, up to the eighth day after the first.
    private static let ever = DateInterval(start: .distantPast, end: noon(8))

    /// A right answer to a card at noon, `offset` days after the first.
    private static func answer(on offset: Int, for person: Person, in journal: Journal) throws {
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: person, at: noon(offset))
    }

    @Test func everyAnswerIsKeptInOrder() async throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: G missed, then right; D right
        try journal.review(card: "circle-G", wasRight: false, box: 1, for: sam, at: Self.noon)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon + 60)
        try journal.review(card: "circle-D", wasRight: true, box: 2, for: sam, at: Self.noon + 120)

        // Assert
        let answers = try await journal.cardAnswers(for: sam, in: Self.day)
        #expect(answers.map(\.cardID) == ["circle-G", "circle-G", "circle-D"])
        #expect(answers.map(\.wasRight) == [false, true, true])
        #expect(answers.map(\.answeredAt) == [Self.noon, Self.noon + 60, Self.noon + 120])
    }

    @Test func onlyTheIntervalsAnswersAreRead() async throws {
        // Arrange: one answer today, one the day after
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.answer(on: 0, for: sam, in: journal)
        try Self.answer(on: 1, for: sam, in: journal)

        // Act
        let answers = try await journal.cardAnswers(for: sam, in: Self.day)

        // Assert
        #expect(answers.map(\.answeredAt) == [Self.noon])
    }

    /// Progress's All reads every answer ever, tens of thousands over a
    /// decade, a span of days a slice from the first answer on: each
    /// slice fetches its own span's answers alone, never the whole
    /// history filtered after, counted as rows fetched, which the outcome
    /// can't show.
    @Test func eachSliceFetchesOnlyTheAnswersOfItsSpan() async throws {
        // Arrange: an answer each day but the second and the fifth
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.answer(on: offset, for: sam, in: journal) }
        var fetched: [Int] = []

        // Act: every answer ever, three days a slice
        let answers = try await journal.cardAnswers(
            for: sam, in: Self.ever, daysASlice: 3, between: {},
            fetched: { fetched.append($0) })

        // Assert: from the first answer, its day and the next two's, then
        // the next three days', then the rest; every answer, oldest first
        #expect(fetched == [2, 2, 2])
        #expect(answers.map(\.answeredAt) == [0, 2, 3, 5, 6, 7].map(Self.noon))
    }

    /// Between slices the main actor runs anything else, a card answered
    /// among it: each slice reads its span as it is then, so an answer
    /// given meanwhile in a span still to come is read, and one in a span
    /// read already isn't.
    @Test func eachSliceReadsItsOwnSpanAsItIsThen() async throws {
        // Arrange: an answer each day but the second and the fifth
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.answer(on: offset, for: sam, in: journal) }
        var slices = 0

        // Act: three days a slice; after the first, the second and the
        // fifth days' answers are given
        let answers = try await journal.cardAnswers(
            for: sam, in: Self.ever, daysASlice: 3,
            between: {
                slices += 1
                guard slices == 1 else { return }
                for offset in [1, 4] { try Self.answer(on: offset, for: sam, in: journal) }
            })

        // Assert: the fifth day's, in the second slice, but not the
        // second's, in the first, read before it was given
        #expect(answers.map(\.answeredAt) == [0, 2, 3, 4, 5, 6, 7].map(Self.noon))
        #expect(slices == 3)
    }

    @Test func noAnswerYetIsNoSlice() async throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var fetched: [Int] = []

        // Act
        let answers = try await journal.cardAnswers(
            for: sam, in: Self.ever, between: {}, fetched: { fetched.append($0) })

        // Assert
        #expect(answers.isEmpty)
        #expect(fetched.isEmpty)
    }
}
