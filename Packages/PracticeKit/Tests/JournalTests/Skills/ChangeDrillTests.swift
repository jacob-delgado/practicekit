import Foundation
import Journal
import SwiftData
import Testing

@MainActor
struct ChangeDrillTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)

    @Test func aChangeKeepsItsLastAndBestMinute() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act: 18, then 31, then 27 changes
        for (offset, count) in [18, 31, 27].enumerated() {
            try journal.recordChanges(
                count, of: "G→D", in: "Song", for: sam, at: Self.monday + Double(offset) * 86_400)
        }

        // Assert
        #expect(
            try journal.changeScores(in: "Song", for: sam)["G→D"] == ChangeScore(last: 27, best: 31)
        )
    }

    @Test func renamingAChangeKeepsItsMinutes() throws {
        // Arrange: drilled under an older name
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.recordChanges(24, of: "A♭m→E", in: "Song", for: sam, at: Self.monday)

        // Act
        try journal.renameChanges { $0 == "A♭m→E" ? "G♯m→E" : $0 }

        // Assert
        let scores = try journal.changeScores(in: "Song", for: sam)
        #expect(scores["G♯m→E"] == ChangeScore(last: 24, best: 24))
        #expect(scores["A♭m→E"] == nil)
    }

    @Test func scoresBelongToOneSongAndOnePerson() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.recordChanges(20, of: "G→D", in: "Song", for: sam, at: Self.monday)

        // Act
        let otherSong = try journal.changeScores(in: "Other", for: sam)
        let otherPerson = try journal.changeScores(in: "Song", for: alex)
        try journal.remove(sam)

        // Assert
        #expect(otherSong.isEmpty && otherPerson.isEmpty)
        #expect(try journal.container.mainContext.fetchCount(FetchDescriptor<ChangeDrill>()) == 0)
    }

    @Test func aVersionTwoJournalOpensWithItsScales() throws {
        // Arrange: a store written by version 2
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "ChangeDrillTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = Journal.url(inLibrary: folder)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let personID: UUID
        do {
            let schema = Schema(versionedSchema: JournalSchemaV2.self)
            let container = try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(
                    schema: schema, url: url, cloudKitDatabase: .none))
            let sam = Person(name: "Sam", role: .student, color: "blue")
            personID = sam.id
            container.mainContext.insert(sam)
            container.mainContext.insert(
                ScaleProgress(personID: sam.id, scaleID: "9-minorPentatonic-1"))
            try container.mainContext.save()
        }

        // Act
        let journal = try Journal(url: url)
        let sam = try #require(try journal.people().first)
        try journal.recordChanges(12, of: "C→G", in: "Song", for: sam, at: Self.monday)

        // Assert
        #expect(sam.id == personID)
        #expect(try journal.scaleProgress(for: sam).count == 1)
        #expect(try journal.changeScores(in: "Song", for: sam)["C→G"]?.best == 12)
    }

    @Test func eachChangeShowsItsMinutesOverTimeAcrossSongs() throws {
        // Arrange: G→D in two songs, C→G once, and Alex's minute
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let noon = Date(timeIntervalSince1970: 1_796_040_000)
        try journal.recordChanges(20, of: "G→D", in: "Song A", for: sam, at: noon)
        try journal.recordChanges(31, of: "G→D", in: "Song B", for: sam, at: noon + 86_400)
        try journal.recordChanges(15, of: "C→G", in: "Song A", for: sam, at: noon + 60)
        try journal.recordChanges(40, of: "G→D", in: "Song A", for: alex, at: noon)

        // Act
        let history = try journal.changeHistory(
            for: sam, in: DateInterval(start: noon - 1, duration: 7 * 86_400))

        // Assert: Sam's alone, oldest first
        #expect(
            history == [
                ChangeMinute(change: "G→D", count: 20, at: noon),
                ChangeMinute(change: "C→G", count: 15, at: noon + 60),
                ChangeMinute(change: "G→D", count: 31, at: noon + 86_400),
            ])
    }
}
