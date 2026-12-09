import Foundation
import Journal
import SwiftData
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
        let journal = try Journal(url: nil)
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

    @Test func coldRunsGoWithThePerson() throws {
        // Arrange
        let (journal, sam) = try Self.passed()
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.recordColdRun(of: "Am-1", clean: true, for: sam, at: Self.monday + Self.aDay)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<ScaleColdRun>()) == 0)
    }

    @Test func coldRunsAreBackedUpAndRestored() throws {
        // Arrange
        let (journal, sam) = try Self.passed()
        try journal.recordColdRun(of: "Am-1", clean: false, for: sam, at: Self.monday + Self.aDay)

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try journal.archive())

        // Assert
        let person = try #require(try restored.people().first { $0.name == "Sam" })
        #expect(
            try restored.scaleColdRuns(for: person) == [
                "Am-1": [
                    ColdRunPlayed(scaleID: "Am-1", at: Self.monday + Self.aDay, isClean: false)
                ]
            ])
    }

    @Test func aVersionNineteenJournalOpensAndKeepsColdRuns() throws {
        // Arrange: a store written by version 19
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionNineteen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV19.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(Person(name: "Sam", role: .student, color: "blue"))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        try journal.recordColdRun(of: "Am-1", clean: true, for: sam, at: Self.monday)

        // Assert
        #expect(try journal.scaleColdRuns(for: sam)["Am-1"]?.count == 1)
    }
}
