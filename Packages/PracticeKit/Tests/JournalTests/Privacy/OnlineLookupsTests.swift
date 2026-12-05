import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct OnlineLookupsTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aPersonNotYetAskedHasNoChoice() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert: nil means ask them
        #expect(try journal.onlineLookups(for: sam) == nil)
    }

    @Test func eachPersonChoosesForThemselvesAndCanChangeTheirMind() throws {
        // Arrange
        let journal = try Journal(url: nil)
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
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.setOnlineLookups(coverArt: true, lyrics: true, for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(
            try journal.container.mainContext.fetchCount(FetchDescriptor<OnlineLookups>()) == 0)
    }

    @Test func theChoiceIsKeptInABackup() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setOnlineLookups(coverArt: true, lyrics: false, for: sam, at: Self.noon)
        let data = try JSONEncoder().encode(try journal.archive())

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(try JSONDecoder().decode(JournalArchive.self, from: data))

        // Assert
        let person = try #require(try restored.people().first { $0.id == sam.id })
        let choice = try #require(try restored.onlineLookups(for: person))
        #expect(choice.coverArt && !choice.lyrics)
    }

    @Test func restoringABackupNeverOverridesAChoiceMadeHere() throws {
        // Arrange: the backup says yes; since then, on this Mac, they said no
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setOnlineLookups(coverArt: true, lyrics: true, for: sam, at: Self.noon)
        let backup = try journal.archive()
        try journal.container.mainContext.delete(
            model: OnlineLookups.self, where: #Predicate { _ in true })
        try journal.setOnlineLookups(
            coverArt: false, lyrics: false, for: sam, at: Self.noon.addingTimeInterval(60))

        // Act
        _ = try journal.restore(backup)

        // Assert: still one choice, still no
        #expect(
            try journal.container.mainContext.fetchCount(FetchDescriptor<OnlineLookups>()) == 1)
        let choice = try #require(try journal.onlineLookups(for: sam))
        #expect(!choice.coverArt && !choice.lyrics)
    }

    @Test func aBackupWithTwoChoicesForOnePersonGivesTheNewest() throws {
        // Arrange: a second, older choice for Sam that said yes
        let source = try Journal(url: nil)
        let sam = try source.addPerson(named: "Sam", role: .student)
        try source.setOnlineLookups(coverArt: false, lyrics: false, for: sam, at: Self.noon)
        var backup = try source.archive()
        let latest = try #require(backup.onlineLookups.first)
        let json = try JSONEncoder().encode(latest)
        var stale = try JSONSerialization.jsonObject(with: json) as? [String: Any] ?? [:]
        stale["id"] = UUID().uuidString
        stale["coverArt"] = true
        stale["chosenAt"] = (stale["chosenAt"] as? Double ?? 0) - 3600
        backup.onlineLookups.append(
            try JSONDecoder().decode(
                JournalArchive.OnlineLookupsRecord.self,
                from: JSONSerialization.data(withJSONObject: stale)))

        // Act
        let restored = try Journal(url: nil)
        _ = try restored.restore(backup)

        // Assert: one choice, the newest (no)
        let person = try #require(try restored.people().first { $0.id == sam.id })
        #expect(
            try restored.container.mainContext.fetchCount(FetchDescriptor<OnlineLookups>()) == 1)
        #expect(try restored.onlineLookups(for: person)?.coverArt == false)
    }

    @Test func aVersionElevenJournalOpensAndTakesAChoice() throws {
        // Arrange: a store written by version 11
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "OnlineLookupsTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV11.self)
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
        let before = try journal.onlineLookups(for: sam)
        try journal.setOnlineLookups(coverArt: true, lyrics: true, for: sam, at: Self.noon)

        // Assert: not asked yet after the upgrade, then chosen
        #expect(before == nil)
        #expect(try journal.onlineLookups(for: sam)?.lyrics == true)
    }
}
