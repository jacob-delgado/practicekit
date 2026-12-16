import Foundation
import Journal
import Testing

@MainActor
struct OnlineLookupsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aPersonNotYetAskedHasNoChoice() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)

        // Act
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Assert: nil means ask them
        #expect(sam.onlineLookups == nil)
    }

    @Test func eachPersonChoosesForThemselvesAndCanChangeTheirMind() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.setOnlineLookups(OnlineLookups(coverArt: true), for: sam, at: Self.noon)
        try journal.setOnlineLookups(OnlineLookups(), for: alex, at: Self.noon)
        try journal.setOnlineLookups(
            OnlineLookups(coverArt: true, lyrics: true), for: sam, at: Self.noon + 60)

        // Assert: the latest choice each; both off is a choice too
        #expect(sam.onlineLookups == OnlineLookups(coverArt: true, lyrics: true))
        #expect(alex.onlineLookups == OnlineLookups())
    }
}
