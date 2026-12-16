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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        try journal.unpass("Am-1", keeping: [], markedKnownAt: Self.monday, for: sam)

        // Assert
        #expect(try journal.gatePartPasses(for: sam).isEmpty)
    }

    @Test func partsPassedBeforeDatesWereKeptCountFromWhenTheScalePassed() throws {
        // Arrange: progress kept without its parts' dates, one scale passed
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let passed = ScaleProgress(personID: sam.id, scaleID: "Am-1")
        passed.partsPassed = ["one", "two", "eyesClosed"]
        passed.passedAt = Self.monday
        let started = ScaleProgress(personID: sam.id, scaleID: "E-open")
        started.partsPassed = ["one"]
        journal.container.mainContext.insert(passed)
        journal.container.mainContext.insert(started)
        try journal.container.mainContext.save()

        // Act
        let passes = try journal.gatePartPasses(for: sam)

        // Assert: the started scale's part, undated, comes first
        #expect(
            passes == [
                PartPassed(scaleID: "E-open", part: "one", at: nil),
                PartPassed(scaleID: "Am-1", part: "eyesClosed", at: Self.monday),
                PartPassed(scaleID: "Am-1", part: "one", at: Self.monday),
                PartPassed(scaleID: "Am-1", part: "two", at: Self.monday),
            ])
    }

    @Test func passesGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.pass("one", of: "Am-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<GatePartPass>()) == 0)
    }

}
