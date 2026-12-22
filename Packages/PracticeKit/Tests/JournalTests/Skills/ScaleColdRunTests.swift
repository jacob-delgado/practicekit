import Foundation
@_spi(JournalInvariants) import Journal
import Testing

/// A passed scale played once from memory: each run kept, and a scale
/// missed too often passed no longer, to pass its first part again.
@MainActor
struct ScaleColdRunTests {
    private static let gate: Set<String> = ["one", "two", "eyesClosed"]
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)
    private static let aDay: TimeInterval = 86_400

    /// A journal with Sam, who passed Am-1 on Monday.
    private static func passed() throws -> (Journal, Person) {
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for part in gate {
            try journal.pass(part, of: "Am-1", allParts: gate, for: sam, at: monday)
        }
        return (journal, sam)
    }

    @Test func eachColdRunIsKeptAndReviewsTheScale() throws {
        // Arrange
        let (journal, sam) = try Self.passed()
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for part in Self.gate {
            try journal.pass(part, of: "Am-1", allParts: Self.gate, for: alex, at: Self.monday)
        }

        // Act
        try journal.recordColdRun(of: "Am-1", clean: true, for: sam, at: Self.monday + Self.aDay)
        try journal.recordColdRun(of: "Am-1", clean: false, for: alex, at: Self.monday)

        // Assert
        #expect(
            try journal.scaleColdRuns(for: sam) == [
                "Am-1": [ColdRunPlayed(scaleID: "Am-1", at: Self.monday + Self.aDay, isClean: true)]
            ])
        let progress = try #require(try journal.scaleProgress(for: sam)["Am-1"])
        #expect(progress.reviewedAt == Self.monday + Self.aDay)
        #expect(progress.passedAt == Self.monday)
    }

    @Test func aSlipKeepsTheMissAndPutsThePartBackToPass() throws {
        // Arrange
        let (journal, sam) = try Self.passed()
        try journal.recordColdRun(of: "Am-1", clean: false, for: sam, at: Self.monday + Self.aDay)

        // Act
        try journal.recordSlip(
            of: "Am-1", relearning: "one", for: sam, at: Self.monday + 3 * Self.aDay)

        // Assert: passed no longer, its other parts kept, both misses kept,
        // the last with the part it put back, and when each part first
        // passed kept for the Journal
        let progress = try #require(try journal.scaleProgress(for: sam)["Am-1"])
        #expect(progress.passedAt == nil)
        #expect(progress.reviewedAt == nil)
        #expect(Set(progress.partsPassed) == ["two", "eyesClosed"])
        let runs = try journal.scaleColdRuns(for: sam)["Am-1"]
        #expect(runs?.map(\.isClean) == [false, false])
        #expect(runs?.map(\.relearnedPart) == [nil, "one"])
        #expect(Set(try journal.gatePartPasses(for: sam).map(\.part)) == Self.gate)
    }

    @Test func passingThePartAgainPassesTheScaleAgain() throws {
        // Arrange
        let (journal, sam) = try Self.passed()
        try journal.recordSlip(of: "Am-1", relearning: "one", for: sam, at: Self.monday + Self.aDay)

        // Act
        try journal.pass(
            "one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday + 2 * Self.aDay)

        // Assert
        let progress = try #require(try journal.scaleProgress(for: sam)["Am-1"])
        #expect(progress.passedAt == Self.monday + 2 * Self.aDay)
    }

    @Test func aRunBeforeTheScalePassesReviewsNothing() throws {
        // Arrange: one part of three passed
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        try journal.recordColdRun(of: "Am-1", clean: true, for: sam, at: Self.monday + Self.aDay)

        // Assert
        let progress = try #require(try journal.scaleProgress(for: sam)["Am-1"])
        #expect(progress.reviewedAt == nil)
        #expect(try journal.scaleColdRuns(for: sam)["Am-1"]?.count == 1)
    }

    @Test func aColdRunOfAScaleNotStartedIsRefused() throws {
        // Arrange
        let (journal, sam) = try Self.passed()

        // Act & Assert
        #expect(throws: Journal.Failure.scaleNotStarted) {
            try journal.recordColdRun(of: "E-open", clean: true, for: sam, at: Self.monday)
        }
        #expect(throws: Journal.Failure.scaleNotStarted) {
            try journal.recordSlip(of: "E-open", relearning: "one", for: sam, at: Self.monday)
        }
    }

    @Test func coldRunsGoWithThePerson() async throws {
        // Arrange
        let (journal, sam) = try Self.passed()
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.recordColdRun(of: "Am-1", clean: true, for: sam, at: Self.monday + Self.aDay)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try journal.rowCounts()["ScaleColdRun"] == 0)
    }

    @Test func theSlipsAreTheRunsThatPutAPartBack() throws {
        // Arrange: Sam's clean run, a miss and a slip of Am-1, and Alex's
        // slip of it
        let (journal, sam) = try Self.passed()
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for part in Self.gate {
            try journal.pass(part, of: "Am-1", allParts: Self.gate, for: alex, at: Self.monday)
        }
        try journal.recordColdRun(of: "Am-1", clean: true, for: sam, at: Self.monday + Self.aDay)
        try journal.recordColdRun(
            of: "Am-1", clean: false, for: sam, at: Self.monday + 2 * Self.aDay)
        try journal.recordSlip(
            of: "Am-1", relearning: "two", for: sam, at: Self.monday + 3 * Self.aDay)
        try journal.recordSlip(of: "Am-1", relearning: "one", for: alex, at: Self.monday)

        // Act
        let slips = try journal.scaleSlips(for: sam)

        // Assert: the slips among every run of Sam's
        let everyRun = try journal.scaleColdRuns(for: sam).values.joined()
        #expect(slips == everyRun.filter { $0.relearnedPart != nil })
        #expect(slips.map(\.relearnedPart) == ["two"])
    }
}
