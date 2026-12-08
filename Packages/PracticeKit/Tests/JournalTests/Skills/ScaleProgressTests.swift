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
        let journal = try Journal(url: nil)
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
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.pass(
            "one", of: "E-minorPentatonic-open", allParts: Self.gate, for: sam, at: Self.monday)
        let progress = try journal.pass(
            "one", of: "E-minorPentatonic-open", allParts: Self.gate, for: sam, at: Self.monday)

        // Assert
        #expect(progress.partsPassed == ["one"])
    }

    @Test func eachPersonHasTheirOwnProgressAndItGoesWithThem() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.pass(
            "one", of: "A-minorPentatonic-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Act
        let alexBefore = try journal.scaleProgress(for: alex)
        try journal.remove(sam)

        // Assert
        #expect(alexBefore.isEmpty)
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<ScaleProgress>()) == 0)
    }

    @Test func aScaleMarkedKnownGoesBackToThePartsItHad() throws {
        // Arrange: "one" passed, then every part at once ("I know this one")
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass("one", of: "A-minor", allParts: Self.gate, for: sam, at: Self.monday)
        for part in Self.gate {
            try journal.pass(part, of: "A-minor", allParts: Self.gate, for: sam, at: Self.monday)
        }

        // Act: undone
        try journal.unpass("A-minor", keeping: ["one"], for: sam)

        // Assert: not passed, with "one" still passed
        let progress = try #require(try journal.scaleProgress(for: sam)["A-minor"])
        #expect(progress.passedAt == nil && progress.partsPassed == ["one"])
    }

    @Test func aScaleMarkedKnownWithNothingBeforeIsForgotten() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for part in Self.gate {
            try journal.pass(part, of: "A-minor", allParts: Self.gate, for: sam, at: Self.monday)
        }

        // Act
        try journal.unpass("A-minor", keeping: [], for: sam)

        // Assert
        #expect(try journal.scaleProgress(for: sam)["A-minor"] == nil)
    }

    @Test func aReviewIsRecorded() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.pass(
            "one", of: "A-minorPentatonic-1", allParts: ["one"], for: sam, at: Self.monday)

        // Act
        try journal.review("A-minorPentatonic-1", for: sam, at: Self.monday + 7 * 86_400)

        // Assert
        #expect(
            try journal.scaleProgress(for: sam)["A-minorPentatonic-1"]?.reviewedAt == Self.monday
                + 7 * 86_400)
    }

    @Test func aVersionOneJournalOpensWithItsPeopleAndCanKeepScales() throws {
        // Arrange: a store written by version 1, before scales existed
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "ScaleProgressTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV1.self)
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
        try journal.pass(
            "one", of: "A-minorPentatonic-1", allParts: Self.gate, for: sam, at: Self.monday)

        // Assert
        #expect(sam.name == "Sam")
        #expect(try journal.scaleProgress(for: sam).count == 1)
    }
}
