import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct ScaleProgressTests {
    private static let gate: Set<String> = ["one", "two", "eyesClosed"]
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)

    @Test func aScaleIsPassedWhenEveryPartOfItsGateIs() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: two parts on Monday, the last on Tuesday
        try journal.pass(
            "one", of: "A-minorPentatonic-1", allParts: Self.gate, for: sam, at: Self.monday)
        let partway = try journal.pass(
            "two", of: "A-minorPentatonic-1", allParts: Self.gate, for: sam, at: Self.monday)
        let partwayPassed = partway.passedAt
        try journal.pass(
            "eyesClosed", of: "A-minorPentatonic-1", allParts: Self.gate, for: sam,
            at: Self.monday + 86_400)

        // Assert
        let progress = try #require(try journal.scaleProgress(for: sam)["A-minorPentatonic-1"])
        #expect(partwayPassed == nil)
        #expect(progress.passedAt == Self.monday + 86_400)
        #expect(Set(progress.partsPassed) == Self.gate)
    }

    @Test func passingAPartTwiceCountsItOnce() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.pass(
            "one", of: "E-minorPentatonic-open", allParts: Self.gate, for: sam, at: Self.monday)
        let progress = try journal.pass(
            "one", of: "E-minorPentatonic-open", allParts: Self.gate, for: sam, at: Self.monday)

        // Assert
        #expect(progress.partsPassed == ["one"])
    }

    @Test func eachPersonHasTheirOwnProgressAndItGoesWithThem() async throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.pass(
            "one", of: "A-minorPentatonic-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        let alexBefore = try journal.scaleProgress(for: alex)
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(alexBefore.isEmpty)
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<ScaleProgress>()) == 0)
    }

    @Test func aScaleMarkedKnownGoesBackToThePartsItHad() throws {
        // Arrange: "one" passed, then every part at once ("I know this one")
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "A-minor", allParts: Self.gate, for: sam, at: Self.monday)
        for part in Self.gate {
            try journal.pass(part, of: "A-minor", allParts: Self.gate, for: sam, at: Self.monday)
        }

        // Act: undone
        try journal.unpass("A-minor", keeping: ["one"], markedKnownAt: Self.monday, for: sam)

        // Assert: not passed, with "one" still passed
        let progress = try #require(try journal.scaleProgress(for: sam)["A-minor"])
        #expect(progress.passedAt == nil && progress.partsPassed == ["one"])
    }

    @Test func aScaleMarkedKnownWithNothingBeforeIsForgotten() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for part in Self.gate {
            try journal.pass(part, of: "A-minor", allParts: Self.gate, for: sam, at: Self.monday)
        }

        // Act
        try journal.unpass("A-minor", keeping: [], markedKnownAt: Self.monday, for: sam)

        // Assert
        #expect(try journal.scaleProgress(for: sam)["A-minor"] == nil)
    }

}
