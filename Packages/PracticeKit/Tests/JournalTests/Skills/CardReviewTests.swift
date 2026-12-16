import Foundation
import Journal
import SwiftData
import Testing

/// Where a person's flash cards stand: each card's box, and its latest
/// answer as far back as the schedule looks.
@MainActor
struct CardReviewTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400

    @Test func aCardStandsInTheBoxOfItsLastAnswer() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: right into box 2, then wrong back to box 1
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)
        try journal.review(
            card: "circle-G", wasRight: false, box: 1, for: sam, at: Self.noon + Self.day)

        // Assert
        let standings = try journal.cardStandings(for: sam, answeredSince: Self.noon - Self.day)
        #expect(
            standings == ["circle-G": CardStanding(box: 1, lastAnsweredAt: Self.noon + Self.day)])
        #expect(try journal.cardBoxes(for: sam) == ["circle-G": 1])
    }

    @Test func aCardAnsweredBeforeTheLookBackKeepsItsBoxAlone() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.review(card: "circle-G", wasRight: true, box: 3, for: sam, at: Self.noon)

        // Act: looking back a week from eight days on
        let standings = try journal.cardStandings(
            for: sam, answeredSince: Self.noon + Self.day)

        // Assert
        #expect(standings == ["circle-G": CardStanding(box: 3, lastAnsweredAt: nil)])
    }

    @Test func eachPersonStandsWithTheirOwnCards() throws {
        // Arrange: Alex answers the same card later
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon)

        // Act
        try journal.review(card: "circle-G", wasRight: false, box: 1, for: alex, at: Self.noon + 60)

        // Assert
        let since = Self.noon - Self.day
        #expect(
            try journal.cardStandings(for: sam, answeredSince: since)
                == ["circle-G": CardStanding(box: 2, lastAnsweredAt: Self.noon)])
        #expect(
            try journal.cardStandings(for: alex, answeredSince: since)
                == ["circle-G": CardStanding(box: 1, lastAnsweredAt: Self.noon + 60)])
    }

    @Test func answersAreCountedForTheCardsAsked() throws {
        // Arrange: G twice, D once
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.review(card: "circle-G", wasRight: false, box: 1, for: sam, at: Self.noon)
        try journal.review(card: "circle-G", wasRight: true, box: 2, for: sam, at: Self.noon + 60)
        try journal.review(card: "circle-D", wasRight: true, box: 2, for: sam, at: Self.noon + 120)

        // Act
        let count = try journal.cardAnswerCount(for: sam, ofCards: ["circle-G", "circle-A"])

        // Assert
        #expect(count == 2)
    }

    @Test func removingAPersonRemovesTheirCardsAndAnswersAlone() async throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.review(card: "circle-G", wasRight: true, box: 2, for: person, at: Self.noon)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        let context = journal.container.mainContext
        #expect(try context.fetchCount(FetchDescriptor<CardReview>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CardAnswer>()) == 1)
        #expect(try journal.cardBoxes(for: alex) == ["circle-G": 2])
    }
}
