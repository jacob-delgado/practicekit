import Foundation
import Journal
import SwiftData
import Testing

/// When each part of a scale's gate was passed, for the block's figure.
@MainActor
struct GatePartPassTests {
    private static let gate: Set<String> = ["one", "two", "eyesClosed"]
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)

    @Test func eachPartKeepsWhenItWasFirstPassed() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: one, then two, then one again
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)
        try journal.pass("two", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday + 60)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday + 120)

        // Assert
        #expect(
            try journal.gatePartPasses(for: sam) == [
                PartPassed(scaleID: "Am-1", part: "one", at: Self.monday),
                PartPassed(scaleID: "Am-1", part: "two", at: Self.monday + 60),
            ])
    }

    @Test func undoingKeepsOnlyTheKeptPartsPasses() throws {
        // Arrange: one passed, then the rest marked known
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)
        for part in ["two", "eyesClosed"] {
            try journal.pass(part, of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday + 60)
        }

        // Act
        try journal.unpass("Am-1", keeping: ["one"], markedKnownAt: Self.monday + 60, for: sam)

        // Assert
        #expect(try journal.gatePartPasses(for: sam).map(\.part) == ["one"])
    }

    @Test func undoingKnowingASlippedScaleKeepsWhenItsPartsFirstPassed() throws {
        // Arrange: passed, slipped weeks later, then marked known
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for part in ["one", "two", "eyesClosed"] {
            try journal.pass(part, of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)
        }
        let weeksLater = Self.monday + 21 * 86_400
        try journal.recordSlip(of: "Am-1", relearning: "one", for: sam, at: weeksLater)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: weeksLater + 60)

        // Act
        try journal.unpass(
            "Am-1", keeping: ["two", "eyesClosed"], markedKnownAt: weeksLater + 60, for: sam)

        // Assert
        #expect(
            try journal.gatePartPasses(for: sam).filter { $0.part == "one" } == [
                PartPassed(scaleID: "Am-1", part: "one", at: Self.monday)
            ])
    }

    @Test func aScaleForgottenLeavesNoPasses() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        try journal.unpass("Am-1", keeping: [], markedKnownAt: Self.monday, for: sam)

        // Assert
        #expect(try journal.gatePartPasses(for: sam).isEmpty)
    }

    @Test func partsPassedBeforeDatesWereKeptCountFromWhenTheScalePassed() throws {
        // Arrange: progress kept without its parts' dates, one scale passed
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let passed = ScaleProgress(personID: sam.id, scaleID: "Am-1")
        passed.partsPassed = ["one", "two", "eyesClosed"]
        passed.passedAt = Self.monday
        let started = ScaleProgress(personID: sam.id, scaleID: "E-open")
        started.partsPassed = ["one"]
        journal.container.mainContext.insert(passed)
        journal.container.mainContext.insert(started)

        // Act
        let passes = try journal.gatePartPasses(for: sam)

        // Assert: the started scale's part, undated, comes first
        #expect(
            passes == [
                PartPassed(scaleID: "E-open", part: "one", at: .distantPast),
                PartPassed(scaleID: "Am-1", part: "eyesClosed", at: Self.monday),
                PartPassed(scaleID: "Am-1", part: "one", at: Self.monday),
                PartPassed(scaleID: "Am-1", part: "two", at: Self.monday),
            ])
    }

    @Test func passesGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GatePartPass>()) == 0)
    }

    @Test func passesAreBackedUpAndRestored() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try journal.archive())

        // Assert
        let person = try #require(try restored.people().first { $0.name == "Sam" })
        #expect(
            try restored.gatePartPasses(for: person) == [
                PartPassed(scaleID: "Am-1", part: "one", at: Self.monday)
            ])
    }

    @Test func aVersionSixteenJournalOpensAndKeepsPasses() throws {
        // Arrange: a store written by version 16
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "VersionSixteen-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV16.self)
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
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Assert
        #expect(try journal.gatePartPasses(for: sam).count == 1)
    }
}
