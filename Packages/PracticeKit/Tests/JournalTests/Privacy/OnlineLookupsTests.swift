import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct OnlineLookupsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aPersonNotYetAskedHasNoChoice() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert: nil means ask them
        #expect(try journal.onlineLookups(for: sam) == nil)
    }

    @Test func eachPersonChoosesForThemselvesAndCanChangeTheirMind() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.setOnlineLookups(coverArt: true, lyrics: false, for: sam, at: Self.noon)
        try journal.setOnlineLookups(coverArt: false, lyrics: false, for: alex, at: Self.noon)
        try journal.setOnlineLookups(
            coverArt: true, lyrics: true, for: sam, at: Self.noon.addingTimeInterval(60))

        // Assert: one record each, the latest choice
        let samChoice = try #require(try journal.onlineLookups(for: sam))
        #expect(samChoice.coverArt && samChoice.lyrics)
        #expect(try journal.onlineLookups(for: alex)?.coverArt == false)
        #expect(
            try journal.container.mainContext.fetchCount(FetchDescriptor<OnlineLookups>()) == 2)
    }

    @Test func theChoiceGoesWithThePerson() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.setOnlineLookups(coverArt: true, lyrics: true, for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(
            try journal.container.mainContext.fetchCount(FetchDescriptor<OnlineLookups>()) == 0)
    }

}
