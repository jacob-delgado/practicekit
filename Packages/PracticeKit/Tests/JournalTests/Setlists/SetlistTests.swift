import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct SetlistTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aSetlistKeepsItsSongsInOrderRepeatsIncluded() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)

        // Act
        try journal.setSongs(["B/Song B", "A/Song A", "B/Song B"], of: setlist)

        // Assert
        let saved = try #require(try journal.setlists(for: sam).first)
        #expect(saved.songPaths == ["B/Song B", "A/Song A", "B/Song B"])
    }

    @Test func eachPersonHasTheirOwnSetlists() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.addSetlist(named: "Sam's", for: sam, at: Self.noon)

        // Assert
        #expect(try journal.setlists(for: alex).isEmpty)
        #expect(try journal.setlists(for: sam).map(\.name) == ["Sam's"])
    }

    @Test func setlistsAreListedOldestFirstAndCanBeRenamedAndRemoved() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let second = try journal.addSetlist(named: "Second", for: sam, at: Self.noon + 60)
        let first = try journal.addSetlist(named: "First", for: sam, at: Self.noon)

        // Act
        try journal.rename(first, to: "Warm-up")
        try journal.remove(second)

        // Assert
        #expect(try journal.setlists(for: sam).map(\.name) == ["Warm-up"])
    }

    @Test func setlistsGoWithThePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)

        // Act
        try journal.remove(sam)

        // Assert
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<Setlist>()) == 0)
    }

    @Test func aVersionTenJournalOpensAndTakesASetlist() throws {
        // Arrange: a store written by version 10
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "SetlistTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            let schema = Schema(versionedSchema: JournalSchemaV10.self)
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
        try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)

        // Assert
        #expect(try journal.setlists(for: sam).count == 1)
    }
}
